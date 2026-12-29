class_name BoatRadarController
extends Node
## Controlador diegético do radar da cabine (SubViewport 256x256 com taxa limitada e placeholder no painel).

const RADAR_CANVAS_SCRIPT := preload("res://boat/radar_screen_canvas.gd")
const VIEWPORT_SIZE: Vector2i = Vector2i(256, 256)

@export var radar_range_meters: float = 260.0
@export var heading_up: bool = true
@export_range(5.0, 20.0, 1.0) var update_hz: float = 12.0
@export var max_active_player_distance: float = 9.0
@export var fear_noise_threshold: float = 48.0
@export var radar_emission_energy: float = 1.15

var _boat: Boat = null
var _map: MapController = null
var _landmarks: MapLandmarkRegistry = null
var _objectives: ObjectivesManager = null
var _psicose: PsicoseManager = null
var _player: Player = null

var _viewport: SubViewport = null
var _canvas: RadarScreenCanvas = null
var _screen_material: StandardMaterial3D = null
var _placeholder_root: Node3D = null
var _used_existing_glb_screen: bool = false

var _active: bool = false
var _power_initialized: bool = false
var _debug_static_forced: bool = false
var _cable_cut_forced: bool = false

var _has_search_area: bool = false
var _search_center_xz: Vector2 = Vector2.ZERO
var _search_radius_m: float = 0.0
var _cached_landmarks: Array[Dictionary] = []

var _sweep_angle_rad: float = 0.0
var _redraw_timer: float = 0.0
var _static_seed: int = 1
var _render_tick_count: int = 0
var _false_echoes: Array[Dictionary] = []
var _echo_spawn_timer: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_ensure_viewport()
	set_active(false)


func bind_boat(target_boat: Boat) -> void:
	_boat = target_boat
	_ensure_viewport()
	rebind_visual_screen()
	_apply_power_state()
	if _active:
		force_refresh_now()
	else:
		_redraw_standby()


func bind_world_systems(
	target_map: MapController,
	target_objectives: ObjectivesManager,
	target_psicose: PsicoseManager,
	target_player: Player
) -> void:
	_disconnect_world_signals()
	_map = target_map
	_objectives = target_objectives
	_psicose = target_psicose
	_player = target_player

	if _map != null and is_instance_valid(_map):
		_landmarks = _map.get_landmark_registry()
		if _landmarks != null and not _landmarks.landmarks_rebuilt.is_connected(_on_landmarks_rebuilt):
			_landmarks.landmarks_rebuilt.connect(_on_landmarks_rebuilt)
		_refresh_landmark_cache()

	if _objectives != null and is_instance_valid(_objectives):
		if not _objectives.search_area_updated.is_connected(_on_search_area_updated):
			_objectives.search_area_updated.connect(_on_search_area_updated)
		if not _objectives.mission_cleared.is_connected(_on_mission_cleared):
			_objectives.mission_cleared.connect(_on_mission_cleared)
		if _objectives.active_mission != null and _objectives.active_search_radius > 0.0:
			_on_search_area_updated(
				_objectives.active_search_center,
				_objectives.active_search_radius,
				_objectives.active_area_hint
			)

	if _psicose != null and is_instance_valid(_psicose) and _psicose.cable_cut_manager != null:
		if not _psicose.cable_cut_manager.cable_cut_executed.is_connected(_on_cable_cut_executed):
			_psicose.cable_cut_manager.cable_cut_executed.connect(_on_cable_cut_executed)


func rebind_visual_screen() -> void:
	_screen_material = null
	if _boat == null or not is_instance_valid(_boat) or _viewport == null:
		return

	var existing_mesh: MeshInstance3D = _boat.find_visual_part("modulo_radar_screen", true)
	if existing_mesh == null:
		existing_mesh = _boat.find_visual_part("monitor_radar", true)
	if existing_mesh == null:
		existing_mesh = _boat.find_visual_part("sensor_radar", true)

	if existing_mesh != null and existing_mesh.mesh != null:
		_used_existing_glb_screen = true
		var s_idx: int = _find_screen_surface_index(existing_mesh)
		var base_mat: Material = existing_mesh.mesh.surface_get_material(s_idx)
		var mat: StandardMaterial3D = (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D if base_mat is StandardMaterial3D else StandardMaterial3D.new()
		_configure_screen_material(mat, _viewport.get_texture())
		existing_mesh.set_surface_override_material(s_idx, mat)
		_screen_material = mat
	else:
		_used_existing_glb_screen = false
		_ensure_placeholder_display()

	_apply_power_state()


func set_active(enabled: bool) -> void:
	if _power_initialized and _active == enabled:
		return
	_power_initialized = true
	_active = enabled
	_ensure_viewport()
	_apply_power_state()
	if _active:
		_redraw_timer = 1.0 / maxf(update_hz, 1.0)
	else:
		_redraw_standby()


func _process(delta: float) -> void:
	if not _active or _boat == null or not is_instance_valid(_boat):
		return
	if not _is_player_near_cabin():
		return

	var interval: float = 1.0 / maxf(update_hz, 1.0)
	_redraw_timer += delta
	if _redraw_timer < interval:
		return
	var step_dt: float = _redraw_timer
	_redraw_timer = 0.0
	_step_and_render(step_dt)


func force_refresh_now() -> void:
	_ensure_viewport()
	_step_and_render(1.0 / maxf(update_hz, 1.0))


func set_debug_static_forced(enabled: bool) -> void:
	_debug_static_forced = enabled
	if _active:
		force_refresh_now()


func is_debug_static_forced() -> bool:
	return _debug_static_forced


func get_radar_state() -> RadarScreenCanvas.RadarState:
	if not _active:
		return RadarScreenCanvas.RadarState.OFF
	if _debug_static_forced:
		return RadarScreenCanvas.RadarState.DEBUG_STATIC
	if _is_cable_cut_active():
		return RadarScreenCanvas.RadarState.CABLE_CUT_STATIC
	if _compute_psychosis_noise() > 0.05:
		return RadarScreenCanvas.RadarState.PSYCHOSIS_NOISE
	return RadarScreenCanvas.RadarState.ACTIVE


func get_radar_state_name() -> String:
	match get_radar_state():
		RadarScreenCanvas.RadarState.OFF:
			return "OFF"
		RadarScreenCanvas.RadarState.ACTIVE:
			return "ACTIVE"
		RadarScreenCanvas.RadarState.PSYCHOSIS_NOISE:
			return "NOISE"
		RadarScreenCanvas.RadarState.CABLE_CUT_STATIC:
			return "CUT_STATIC"
		RadarScreenCanvas.RadarState.DEBUG_STATIC:
			return "DBG_STATIC"
		_:
			return "OFF"


func is_using_glb_screen() -> bool:
	return _used_existing_glb_screen


func get_render_tick_count() -> int:
	return _render_tick_count


func get_viewport_size() -> Vector2i:
	return _viewport.size if _viewport != null else VIEWPORT_SIZE


func get_radar_texture() -> Texture2D:
	return _viewport.get_texture() if _viewport != null else null


func get_placeholder_root() -> Node3D:
	return _placeholder_root if _placeholder_root != null and is_instance_valid(_placeholder_root) else null


func get_canvas_snapshot() -> Dictionary:
	if _canvas == null:
		return {}
	return {
		"state": int(_canvas.radar_state),
		"has_search_area": _canvas.has_search_area,
		"search_center_xz": _canvas.search_center_xz,
		"search_radius_m": _canvas.search_radius_m,
		"landmark_count": _canvas.landmark_entries.size(),
		"false_echo_count": _canvas.false_echoes.size(),
		"noise_intensity": _canvas.noise_intensity,
	}


func _step_and_render(step_dt: float) -> void:
	if _canvas == null or _viewport == null:
		return
	var state: RadarScreenCanvas.RadarState = get_radar_state()
	var noise_val: float = _compute_psychosis_noise()

	_sweep_angle_rad = wrapf(_sweep_angle_rad + step_dt * 1.65, 0.0, TAU)
	_static_seed += 1
	_update_false_echoes(step_dt, noise_val, state == RadarScreenCanvas.RadarState.PSYCHOSIS_NOISE)

	var boat_pos: Vector3 = _boat.global_position if _boat != null else Vector3.ZERO
	var fwd3: Vector3 = -_boat.global_transform.basis.x if _boat != null else Vector3.LEFT
	var fwd_xz := Vector2(fwd3.x, fwd3.z)
	if fwd_xz.length_squared() <= 0.0001:
		fwd_xz = Vector2(-1.0, 0.0)
	else:
		fwd_xz = fwd_xz.normalized()

	var hide_mission: bool = (
		state == RadarScreenCanvas.RadarState.CABLE_CUT_STATIC
		or state == RadarScreenCanvas.RadarState.DEBUG_STATIC
	)
	_canvas.radar_state = state
	_canvas.heading_up = heading_up
	_canvas.radar_range_meters = radar_range_meters
	_canvas.boat_pos_xz = Vector2(boat_pos.x, boat_pos.z)
	_canvas.boat_forward_xz = fwd_xz
	_canvas.sweep_angle_rad = _sweep_angle_rad
	_canvas.landmark_entries = _cached_landmarks
	_canvas.has_search_area = _has_search_area and not hide_mission
	_canvas.search_center_xz = _search_center_xz
	_canvas.search_radius_m = _search_radius_m
	_canvas.noise_intensity = noise_val
	_canvas.false_echoes = _false_echoes
	_canvas.static_seed = _static_seed
	_canvas.queue_redraw()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_render_tick_count += 1


func _update_false_echoes(step_dt: float, noise_val: float, allow_spawn: bool) -> void:
	for i: int in range(_false_echoes.size() - 1, -1, -1):
		var rem: float = float(_false_echoes[i].get("remaining", 0.0)) - step_dt
		if rem <= 0.0:
			_false_echoes.remove_at(i)
		else:
			var max_life: float = maxf(float(_false_echoes[i].get("duration", 1.0)), 0.1)
			_false_echoes[i]["remaining"] = rem
			_false_echoes[i]["alpha"] = clampf(rem / max_life, 0.0, 1.0)

	if not allow_spawn:
		return
	_echo_spawn_timer -= step_dt
	if _echo_spawn_timer <= 0.0 and _false_echoes.size() < 3:
		_echo_spawn_timer = lerpf(4.2, 1.4, noise_val)
		if _rng.randf() < (0.30 + noise_val * 0.50):
			var ang: float = _rng.randf_range(0.0, TAU)
			var dist: float = _rng.randf_range(0.28, 0.86)
			var dur: float = _rng.randf_range(0.65, 1.55)
			_false_echoes.append({
				"pos_norm": Vector2(cos(ang) * dist, sin(ang) * dist),
				"remaining": dur,
				"duration": dur,
				"alpha": 0.85,
			})


func _is_player_near_cabin() -> bool:
	if _boat == null or _player == null or not is_instance_valid(_player):
		return true
	if _player.state_machine != null and _player.state_machine.get_main_state() == PlayerStateMachine.MainState.PILOTING:
		return true
	var cabin_pos: Vector3 = _boat.cabin_marker.global_position if _boat.cabin_marker != null else _boat.global_position
	return _player.global_position.distance_to(cabin_pos) <= max_active_player_distance


func _is_cable_cut_active() -> bool:
	if _cable_cut_forced:
		return true
	if _psicose != null and is_instance_valid(_psicose) and _psicose.cable_cut_manager != null:
		return _psicose.cable_cut_manager.has_cut_occurred
	return false


func _compute_psychosis_noise() -> float:
	if _psicose == null or not is_instance_valid(_psicose):
		return 0.0
	var fear: float = _psicose.get_fear()
	var fear_noise: float = 0.0
	if fear >= fear_noise_threshold:
		fear_noise = clampf((fear - fear_noise_threshold) / maxf(100.0 - fear_noise_threshold, 1.0), 0.0, 1.0)
	var psy_boost: float = 0.45 if _psicose._active_type != PsicoseManager.PsychosisType.NONE else 0.0
	return clampf(maxf(fear_noise, psy_boost), 0.0, 1.0)


func _ensure_viewport() -> void:
	if _viewport == null:
		_viewport = SubViewport.new()
		_viewport.name = "RadarScreenViewport"
		_viewport.size = VIEWPORT_SIZE
		_viewport.disable_3d = true
		_viewport.transparent_bg = false
		_viewport.gui_disable_input = true
		_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_viewport)

		_canvas = RADAR_CANVAS_SCRIPT.new() as RadarScreenCanvas
		_canvas.name = "RadarScreenCanvas"
		_canvas.radar_state = RadarScreenCanvas.RadarState.OFF
		_viewport.add_child(_canvas)


func _ensure_placeholder_display() -> void:
	if _boat == null:
		return
	var parent_node: Node3D = _boat.visual_pivot if _boat.visual_pivot != null else _boat.visual_root
	if parent_node == null:
		return

	var old_holder: Node3D = parent_node.get_node_or_null(NodePath("RadarDisplayPlaceholder")) as Node3D
	if old_holder != null:
		parent_node.remove_child(old_holder)
		old_holder.queue_free()

	_placeholder_root = Node3D.new()
	_placeholder_root.name = "RadarDisplayPlaceholder"

	# Calcula posição limpa à direita de sensor_produnidade dentro do painel sem obstruir o para-brisa.
	var anchor_local := Vector3(-2.97, 1.50, 0.365)
	var depth_info: Dictionary = _boat.get_part_bounds_local("sensor_produnidade")
	if bool(depth_info.get("valid", false)):
		var depth_aabb: AABB = depth_info["aabb"] as AABB
		anchor_local = Vector3(
			depth_aabb.get_center().x + 0.015,
			minf(depth_aabb.get_center().y, 1.505),
			depth_aabb.end.z + 0.145
		)
	var local_xf := Transform3D(
		Basis(Vector3.UP, PI * 0.5 + deg_to_rad(14.0)) * Basis(Vector3.RIGHT, deg_to_rad(-25.7)),
		anchor_local
	)
	var pivot_xf_inv: Transform3D = Transform3D.IDENTITY
	if _boat.visual_pivot != null:
		pivot_xf_inv = _boat.visual_pivot.transform.affine_inverse()
	_placeholder_root.transform = pivot_xf_inv * local_xf
	parent_node.add_child(_placeholder_root)

	var casing_mat := StandardMaterial3D.new()
	casing_mat.albedo_color = Color(0.11, 0.125, 0.135, 1.0)
	casing_mat.roughness = 0.72
	casing_mat.metallic = 0.45

	var casing := MeshInstance3D.new()
	casing.name = "RadarCasingMesh"
	var casing_box := BoxMesh.new()
	casing_box.size = Vector3(0.225, 0.225, 0.042)
	casing.mesh = casing_box
	casing.position = Vector3(0.0, 0.0, -0.022)
	casing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	casing.material_override = casing_mat
	_placeholder_root.add_child(casing)

	var screen_mesh := MeshInstance3D.new()
	screen_mesh.name = "radar_screen_mesh"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.198, 0.198)
	screen_mesh.mesh = quad
	screen_mesh.position = Vector3(0.0, 0.0, 0.001)
	screen_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var screen_mat := StandardMaterial3D.new()
	_configure_screen_material(screen_mat, _viewport.get_texture())
	screen_mesh.material_override = screen_mat
	_screen_material = screen_mat
	_placeholder_root.add_child(screen_mesh)


func _configure_screen_material(mat: StandardMaterial3D, vp_tex: Texture2D) -> void:
	mat.albedo_color = Color.WHITE
	mat.albedo_texture = vp_tex
	mat.emission_enabled = true
	mat.emission = Color.WHITE
	mat.emission_texture = vp_tex
	mat.emission_energy_multiplier = 0.0
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST


func _apply_power_state() -> void:
	if _canvas != null:
		_canvas.radar_state = get_radar_state()
	if _screen_material != null:
		_screen_material.emission_energy_multiplier = radar_emission_energy if _active else 0.0


func _redraw_standby() -> void:
	if _canvas != null and _viewport != null:
		_canvas.radar_state = RadarScreenCanvas.RadarState.OFF
		_canvas.queue_redraw()
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _find_screen_surface_index(mesh_instance: MeshInstance3D) -> int:
	if mesh_instance == null or mesh_instance.mesh == null:
		return 0
	var count: int = mesh_instance.mesh.get_surface_count()
	for i: int in range(count):
		var mat: Material = mesh_instance.mesh.surface_get_material(i)
		if mat != null and mat.resource_name.to_lower().contains("screen"):
			return i
	return maxi(count - 1, 0)


func _refresh_landmark_cache() -> void:
	if _landmarks != null and is_instance_valid(_landmarks):
		_cached_landmarks = _landmarks.get_radar_entries()
	else:
		_cached_landmarks = []


func _on_landmarks_rebuilt(_count: int) -> void:
	_refresh_landmark_cache()
	if _active:
		force_refresh_now()


func _on_search_area_updated(center: Vector3, radius: float, _hint: String) -> void:
	_has_search_area = radius > 0.0
	_search_center_xz = Vector2(center.x, center.z)
	_search_radius_m = maxf(radius, 0.0)
	if _active:
		force_refresh_now()


func _on_mission_cleared() -> void:
	_has_search_area = false
	_search_center_xz = Vector2.ZERO
	_search_radius_m = 0.0
	_cable_cut_forced = false
	if _active:
		force_refresh_now()


func _on_cable_cut_executed(_player_pos: Vector3) -> void:
	_cable_cut_forced = true
	if _active:
		force_refresh_now()


func _disconnect_world_signals() -> void:
	if _landmarks != null and is_instance_valid(_landmarks):
		if _landmarks.landmarks_rebuilt.is_connected(_on_landmarks_rebuilt):
			_landmarks.landmarks_rebuilt.disconnect(_on_landmarks_rebuilt)
	if _objectives != null and is_instance_valid(_objectives):
		if _objectives.search_area_updated.is_connected(_on_search_area_updated):
			_objectives.search_area_updated.disconnect(_on_search_area_updated)
		if _objectives.mission_cleared.is_connected(_on_mission_cleared):
			_objectives.mission_cleared.disconnect(_on_mission_cleared)
	if _psicose != null and is_instance_valid(_psicose) and _psicose.cable_cut_manager != null:
		if _psicose.cable_cut_manager.cable_cut_executed.is_connected(_on_cable_cut_executed):
			_psicose.cable_cut_manager.cable_cut_executed.disconnect(_on_cable_cut_executed)
	_landmarks = null
