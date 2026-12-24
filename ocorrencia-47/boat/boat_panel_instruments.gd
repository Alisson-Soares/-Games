class_name BoatPanelInstruments
extends Node
## Controlador modular dos dois monitores do painel da cabine (velocidade e profundidade).

const PANEL_CANVAS_SCRIPT := preload("res://boat/panel_screen_canvas.gd")

const VIEWPORT_SIZE: Vector2i = Vector2i(256, 256)
const DEPTH_SAMPLE_COUNT: int = 48
const DEPTH_SAMPLE_INTERVAL: float = 0.15
const DEPTH_SAMPLE_MIN_DISTANCE: float = 0.6
const SPEED_EMISSION_ENERGY: float = 1.30
const DEPTH_EMISSION_ENERGY: float = 1.35

var _boat: Boat = null
var _active: bool = false
var _power_initialized: bool = false

var _speed_viewport: SubViewport = null
var _depth_viewport: SubViewport = null
var _speed_canvas: PanelScreenCanvas = null
var _depth_canvas: PanelScreenCanvas = null

var _speed_screen_material: BaseMaterial3D = null
var _depth_screen_material: BaseMaterial3D = null

var _depth_samples: PackedFloat32Array = PackedFloat32Array()
var _sample_timer: float = 0.0
var _last_sample_pos: Vector3 = Vector3.ZERO
var _sonar_max_depth: float = 25.0

var _last_speed_display: String = ""
var _last_depth_display: String = ""


func _ready() -> void:
	_ensure_viewports()
	NavigationMetrics.connect_metrics_changed(_on_metrics_changed)
	set_active(false)


func _exit_tree() -> void:
	NavigationMetrics.disconnect_metrics_changed(_on_metrics_changed)


func bind_boat(target_boat: Boat) -> void:
	_boat = target_boat
	_ensure_viewports()
	rebind_visual_screens()
	_apply_power_state()
	if _active:
		_seed_depth_history()
		_refresh_readings(true)
	else:
		_redraw_standby()


func rebind_visual_screens() -> void:
	_speed_screen_material = null
	_depth_screen_material = null
	if _boat == null:
		return

	var speed_mesh: MeshInstance3D = _boat.find_visual_part("sensor_velocidade", true)
	if speed_mesh != null and _speed_viewport != null:
		var speed_idx: int = _find_screen_surface_index(speed_mesh, "speed")
		_speed_screen_material = _bind_viewport_to_mesh_surface(speed_mesh, speed_idx, _speed_viewport.get_texture())

	var depth_mesh: MeshInstance3D = _boat.find_visual_part("sensor_produnidade", true)
	if depth_mesh == null:
		depth_mesh = _boat.find_visual_part("sensor_profundidade", true)
	if depth_mesh != null and _depth_viewport != null:
		var depth_idx: int = _find_screen_surface_index(depth_mesh, "depth")
		_depth_screen_material = _bind_viewport_to_mesh_surface(depth_mesh, depth_idx, _depth_viewport.get_texture())

	_apply_power_state()


func set_active(enabled: bool) -> void:
	if _power_initialized and _active == enabled:
		return
	_power_initialized = true
	_active = enabled
	_ensure_viewports()
	_apply_power_state()
	if _active:
		_seed_depth_history()
		_sample_timer = 0.0
		_refresh_readings(true)
		if _speed_viewport != null:
			_speed_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		if _depth_viewport != null:
			_depth_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	else:
		_redraw_standby()
		if _speed_viewport != null:
			_speed_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		if _depth_viewport != null:
			_depth_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _process(delta: float) -> void:
	if not _active or _boat == null:
		return

	_sample_timer += delta
	var moved_sq: float = Vector2(
		_boat.global_position.x - _last_sample_pos.x,
		_boat.global_position.z - _last_sample_pos.z
	).length_squared()
	var should_push_depth: bool = (
		_sample_timer >= DEPTH_SAMPLE_INTERVAL
		or moved_sq >= DEPTH_SAMPLE_MIN_DISTANCE * DEPTH_SAMPLE_MIN_DISTANCE
	)
	if should_push_depth:
		_sample_timer = 0.0
		_push_depth_sample(_sample_current_depth_meters())
		_last_sample_pos = _boat.global_position

	_refresh_readings(false)


func _on_metrics_changed(_speed_metric_id: String, _depth_metric_id: String) -> void:
	if _active:
		_refresh_readings(true)


func _ensure_viewports() -> void:
	if _speed_viewport == null:
		_speed_viewport = _create_screen_viewport("SpeedScreenViewport")
		_speed_canvas = _create_screen_canvas(PanelScreenCanvas.ScreenMode.SPEED, "SpeedScreenCanvas")
		_speed_viewport.add_child(_speed_canvas)

	if _depth_viewport == null:
		_depth_viewport = _create_screen_viewport("DepthScreenViewport")
		_depth_canvas = _create_screen_canvas(PanelScreenCanvas.ScreenMode.DEPTH, "DepthScreenCanvas")
		_depth_viewport.add_child(_depth_canvas)


func _create_screen_viewport(vp_name: String) -> SubViewport:
	var vp := SubViewport.new()
	vp.name = vp_name
	vp.size = VIEWPORT_SIZE
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.gui_disable_input = true
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	return vp


func _create_screen_canvas(mode: PanelScreenCanvas.ScreenMode, canvas_name: String) -> PanelScreenCanvas:
	var canvas: PanelScreenCanvas = PANEL_CANVAS_SCRIPT.new() as PanelScreenCanvas
	canvas.name = canvas_name
	canvas.screen_mode = mode
	canvas.is_powered = false
	return canvas


func _find_screen_surface_index(mesh_instance: MeshInstance3D, hint: String) -> int:
	if mesh_instance == null or mesh_instance.mesh == null:
		return 0
	var count: int = mesh_instance.mesh.get_surface_count()
	for i: int in range(count):
		var mat: Material = mesh_instance.mesh.surface_get_material(i)
		if mat != null and mat.resource_name.to_lower().contains("screen"):
			return i
	if not hint.is_empty():
		for i: int in range(count):
			var mat: Material = mesh_instance.mesh.surface_get_material(i)
			if mat != null and mat.resource_name.to_lower().contains(hint):
				return i
	if count > 2:
		return 2
	return maxi(count - 1, 0)


func _bind_viewport_to_mesh_surface(
	mesh_instance: MeshInstance3D,
	surface_idx: int,
	vp_texture: Texture2D
) -> BaseMaterial3D:
	if mesh_instance == null or mesh_instance.mesh == null:
		return null
	if surface_idx < 0 or surface_idx >= mesh_instance.mesh.get_surface_count():
		return null

	var base_mat: Material = mesh_instance.get_surface_override_material(surface_idx)
	if base_mat == null:
		base_mat = mesh_instance.mesh.surface_get_material(surface_idx)

	var mat: BaseMaterial3D = null
	if base_mat is BaseMaterial3D:
		mat = (base_mat as BaseMaterial3D).duplicate() as BaseMaterial3D
	else:
		mat = StandardMaterial3D.new()

	mat.albedo_color = Color.WHITE
	mat.albedo_texture = vp_texture
	mat.emission_enabled = true
	mat.emission = Color.WHITE
	mat.emission_texture = vp_texture
	mat.emission_energy_multiplier = 0.0
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mesh_instance.set_surface_override_material(surface_idx, mat)
	return mat


func _apply_power_state() -> void:
	if _speed_canvas != null:
		_speed_canvas.is_powered = _active
	if _depth_canvas != null:
		_depth_canvas.is_powered = _active
	if _speed_screen_material != null:
		_speed_screen_material.emission_energy_multiplier = SPEED_EMISSION_ENERGY if _active else 0.0
	if _depth_screen_material != null:
		_depth_screen_material.emission_energy_multiplier = DEPTH_EMISSION_ENERGY if _active else 0.0


func _redraw_standby() -> void:
	if _speed_canvas != null:
		_speed_canvas.is_powered = false
		_speed_canvas.readout_text = ""
		_speed_canvas.speed_ratio = 0.0
		_speed_canvas.queue_redraw()
	if _depth_canvas != null:
		_depth_canvas.is_powered = false
		_depth_canvas.readout_text = ""
		_depth_canvas.queue_redraw()


func _seed_depth_history() -> void:
	_depth_samples.resize(DEPTH_SAMPLE_COUNT)
	if _boat == null:
		_depth_samples.fill(0.0)
		_sonar_max_depth = 25.0
		return

	_last_sample_pos = _boat.global_position
	var aft_dir: Vector3 = _boat.global_transform.basis.x
	aft_dir.y = 0.0
	if aft_dir.length_squared() <= 0.0001:
		aft_dir = Vector3.RIGHT
	else:
		aft_dir = aft_dir.normalized()

	var max_found: float = 0.0
	for i: int in range(DEPTH_SAMPLE_COUNT):
		var steps_back: float = float(DEPTH_SAMPLE_COUNT - 1 - i)
		var sample_pos: Vector3 = _boat.global_position + aft_dir * (steps_back * 1.1)
		var d: float = _sample_depth_at(sample_pos.x, sample_pos.z)
		_depth_samples[i] = d
		if d > max_found:
			max_found = d

	_sonar_max_depth = _compute_target_sonar_scale(max_found)


func _push_depth_sample(depth_m: float) -> void:
	if _depth_samples.size() != DEPTH_SAMPLE_COUNT:
		_depth_samples.resize(DEPTH_SAMPLE_COUNT)
		_depth_samples.fill(depth_m)
		return
	for i: int in range(DEPTH_SAMPLE_COUNT - 1):
		_depth_samples[i] = _depth_samples[i + 1]
	_depth_samples[DEPTH_SAMPLE_COUNT - 1] = depth_m

	var max_found: float = 0.0
	for d: float in _depth_samples:
		if d > max_found:
			max_found = d
	var target_scale: float = _compute_target_sonar_scale(max_found)
	_sonar_max_depth = lerpf(_sonar_max_depth, target_scale, 0.25)


func _compute_target_sonar_scale(max_depth_seen: float) -> float:
	if max_depth_seen <= 16.0:
		return maxf(20.0, max_depth_seen * 1.35)
	if max_depth_seen <= 52.0:
		return maxf(35.0, max_depth_seen * 1.25)
	return maxf(70.0, max_depth_seen * 1.20)


func _sample_current_depth_meters() -> float:
	if _boat == null:
		return 0.0
	return _sample_depth_at(_boat.global_position.x, _boat.global_position.z)


func _sample_depth_at(x: float, z: float) -> float:
	if _boat == null or _boat.ocean == null:
		return 0.0
	if _boat.ocean.has_method(&"get_depth_at"):
		return maxf(float(_boat.ocean.get_depth_at(x, z)), 0.0)
	if _boat.ocean.has_method(&"get_seabed_info_at"):
		var info: Dictionary = _boat.ocean.get_seabed_info_at(x, z)
		return maxf(float(info.get("depth", 0.0)), 0.0)
	return 0.0


func _refresh_readings(force_redraw: bool) -> void:
	var speed_mps: float = _boat.current_forward_speed if _boat != null else 0.0
	var max_speed_mps: float = maxf(_boat.max_forward_speed if _boat != null else 11.5, 0.1)
	var ratio: float = clampf(absf(speed_mps) / max_speed_mps, 0.0, 1.0)
	var reversing: bool = speed_mps < -0.05
	var speed_text: String = NavigationMetrics.format_speed_from_mps(absf(speed_mps))
	if reversing:
		speed_text = "R " + speed_text

	var depth_m: float = _sample_current_depth_meters()
	var depth_text: String = NavigationMetrics.format_depth_from_meters(depth_m)

	var changed: bool = force_redraw or speed_text != _last_speed_display or depth_text != _last_depth_display
	_last_speed_display = speed_text
	_last_depth_display = depth_text

	if _speed_canvas != null:
		_speed_canvas.is_powered = _active
		_speed_canvas.speed_ratio = ratio
		_speed_canvas.is_reversing = reversing
		_speed_canvas.readout_text = speed_text
		if changed or _active:
			_speed_canvas.queue_redraw()

	if _depth_canvas != null:
		_depth_canvas.is_powered = _active
		_depth_canvas.depth_samples = _depth_samples
		_depth_canvas.sonar_max_depth = _sonar_max_depth
		_depth_canvas.readout_text = depth_text
		if changed or _active:
			_depth_canvas.queue_redraw()


func is_active() -> bool:
	return _active


func get_speed_texture() -> Texture2D:
	return _speed_viewport.get_texture() if _speed_viewport != null else null


func get_depth_texture() -> Texture2D:
	return _depth_viewport.get_texture() if _depth_viewport != null else null


func get_last_speed_display() -> String:
	return _last_speed_display


func get_last_depth_display() -> String:
	return _last_depth_display


func get_speed_screen_material() -> BaseMaterial3D:
	return _speed_screen_material


func get_depth_screen_material() -> BaseMaterial3D:
	return _depth_screen_material
