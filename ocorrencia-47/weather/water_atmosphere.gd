class_name WaterAtmosphere
extends Node
## Transição visual e atmosférica entre superfície (dirigida pelo WeatherSystem) e ambiente submerso.

@export var transition_speed: float = 6.5

var _weather: WeatherSystem = null
var _ocean: Ocean = null

var _underwater_blend: float = 0.0
var _submersion_depth: float = 0.0
var _psychosis_visibility_drop: float = 0.0
var _psychosis_visibility_target: float = 0.0
var _caffeine_vision_penalty: float = 0.0
var _caffeine_vision_penalty_target: float = 0.0
var _masked_external_lights: Dictionary = {}
var _external_light_scan_timer: float = 0.0
var _external_lights_blocked: bool = false


func _ready() -> void:
	process_priority = 0
	_weather = get_parent() as WeatherSystem
	_ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean


func _exit_tree() -> void:
	_restore_external_lights()


func set_ocean(target_ocean: Ocean) -> void:
	_ocean = target_ocean


func get_underwater_blend() -> float:
	return _underwater_blend


func is_underwater() -> bool:
	return _underwater_blend > 0.05


func get_submersion_depth() -> float:
	return _submersion_depth


func set_psychosis_visibility_drop(intensity: float) -> void:
	_psychosis_visibility_target = clampf(intensity, 0.0, 1.0)


func get_psychosis_visibility_drop() -> float:
	return _psychosis_visibility_drop


func set_caffeine_vision_penalty(intensity: float) -> void:
	_caffeine_vision_penalty_target = clampf(intensity, 0.0, 1.0)


func get_caffeine_vision_penalty() -> float:
	return _caffeine_vision_penalty


func _process(delta: float) -> void:
	if _weather == null:
		_weather = get_parent() as WeatherSystem
	if _weather == null:
		return

	var env: Environment = _weather.get_runtime_environment()
	if env == null:
		return
	var sky_mat: ShaderMaterial = _weather.get_sky_material()
	var sun: DirectionalLight3D = _weather.get_sun_light()
	var surface: Dictionary = _weather.get_surface_atmosphere_state()
	if surface.is_empty():
		return

	if _ocean == null or not is_instance_valid(_ocean):
		_ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean

	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null or _ocean == null:
		_underwater_blend = 0.0
		_submersion_depth = 0.0
		_restore_external_lights()
		_apply_surface_state(env, sky_mat, sun, surface)
		return

	var cam_pos: Vector3 = cam.global_position
	var water_y: float = _ocean.get_wave_height(cam_pos)
	var inside_boat_mask: bool = _ocean.is_point_blocked_by_boat(cam_pos)
	var submersion_m: float = maxf(water_y - cam_pos.y, 0.0) if not inside_boat_mask else 0.0
	_submersion_depth = submersion_m
	var target_blend: float = 1.0 if submersion_m > 0.02 else 0.0

	var alpha: float = 1.0 - exp(-transition_speed * delta)
	_underwater_blend = lerpf(_underwater_blend, target_blend, alpha)
	_psychosis_visibility_drop = lerpf(_psychosis_visibility_drop, _psychosis_visibility_target, alpha)
	_caffeine_vision_penalty = lerpf(_caffeine_vision_penalty, _caffeine_vision_penalty_target, alpha)
	_weather.update_rain_particles(cam_pos, _underwater_blend)

	var should_block_external: bool = _submersion_depth > 0.06 and _underwater_blend > 0.35
	_update_external_light_blocking(should_block_external, delta)

	if _underwater_blend <= 0.005:
		_underwater_blend = 0.0
		_apply_surface_state(env, sky_mat, sun, surface)
		return

	var surf_fog_col: Color = surface["fog_color"] as Color
	var surf_fog_density: float = float(surface["fog_density"])
	var surf_fog_sky_affect: float = float(surface["fog_sky_affect"])
	var surf_ambient_col: Color = surface["ambient_color"] as Color
	var surf_ambient_energy: float = float(surface["ambient_energy"])
	var surf_sun_energy: float = float(surface["sun_energy"])

	var col_depth: float = maxf(-cam_pos.y, submersion_m)
	var target_fog_col: Color
	var target_fog_density: float
	var target_ambient_col: Color
	var target_ambient_energy: float
	var target_sun_energy: float

	if col_depth <= 15.0:
		var t_s: float = clampf(col_depth / 15.0, 0.0, 1.0)
		target_fog_col = Color(0.08, 0.17, 0.20, 1.0).lerp(Color(0.04, 0.10, 0.14, 1.0), t_s)
		target_fog_density = lerpf(0.018, 0.028, t_s)
		target_ambient_col = Color(0.20, 0.30, 0.33, 1.0).lerp(Color(0.13, 0.21, 0.26, 1.0), t_s)
		target_ambient_energy = lerpf(0.38, 0.24, t_s)
		target_sun_energy = 0.0
	elif col_depth <= 50.0:
		var t_o: float = clampf((col_depth - 15.0) / 35.0, 0.0, 1.0)
		target_fog_col = Color(0.04, 0.10, 0.14, 1.0).lerp(Color(0.015, 0.035, 0.065, 1.0), t_o)
		target_fog_density = lerpf(0.028, 0.048, t_o)
		target_ambient_col = Color(0.13, 0.21, 0.26, 1.0).lerp(Color(0.05, 0.09, 0.14, 1.0), t_o)
		target_ambient_energy = lerpf(0.24, 0.09, t_o)
		target_sun_energy = 0.0
	else:
		var t_a: float = clampf((col_depth - 50.0) / 75.0, 0.0, 1.0)
		target_fog_col = Color(0.015, 0.035, 0.065, 1.0).lerp(Color(0.004, 0.008, 0.018, 1.0), t_a)
		target_fog_density = lerpf(0.048, 0.078, t_a)
		target_ambient_col = Color(0.05, 0.09, 0.14, 1.0).lerp(Color(0.012, 0.020, 0.038, 1.0), t_a)
		target_ambient_energy = lerpf(0.09, 0.02, t_a)
		target_sun_energy = 0.0

	var blended_fog_col: Color = surf_fog_col.lerp(target_fog_col, _underwater_blend)
	var fog_mult: float = lerpf(1.0, 1.55, _psychosis_visibility_drop) * lerpf(1.0, 2.5, _caffeine_vision_penalty)
	var amb_mult: float = lerpf(1.0, 0.78, _psychosis_visibility_drop) * lerpf(1.0, 0.80, _caffeine_vision_penalty)
	env.background_color = blended_fog_col
	env.fog_light_color = blended_fog_col
	env.fog_density = lerpf(surf_fog_density, target_fog_density, _underwater_blend) * fog_mult
	env.fog_sky_affect = lerpf(surf_fog_sky_affect, 1.0, _underwater_blend)
	env.ambient_light_color = surf_ambient_col.lerp(target_ambient_col, _underwater_blend)
	env.ambient_light_energy = lerpf(surf_ambient_energy, target_ambient_energy, _underwater_blend) * amb_mult
	if sun != null:
		sun.light_energy = lerpf(surf_sun_energy, target_sun_energy, _underwater_blend)
	if sky_mat != null:
		sky_mat.set_shader_parameter(&"underwater_blend", _underwater_blend)
		sky_mat.set_shader_parameter(&"underwater_color", target_fog_col)


func _apply_surface_state(
	env: Environment,
	sky_mat: ShaderMaterial,
	sun: DirectionalLight3D,
	surface: Dictionary
) -> void:
	var fog_col: Color = surface["fog_color"] as Color
	var fog_mult: float = lerpf(1.0, 1.55, _psychosis_visibility_drop) * lerpf(1.0, 3.6, _caffeine_vision_penalty)
	var amb_mult: float = lerpf(1.0, 0.78, _psychosis_visibility_drop) * lerpf(1.0, 0.80, _caffeine_vision_penalty)
	env.background_color = fog_col
	env.fog_light_color = fog_col
	env.fog_density = float(surface["fog_density"]) * fog_mult
	env.fog_sky_affect = lerpf(float(surface["fog_sky_affect"]), 0.95, _caffeine_vision_penalty)
	env.ambient_light_color = surface["ambient_color"] as Color
	env.ambient_light_energy = float(surface["ambient_energy"]) * amb_mult
	if sun != null:
		sun.light_energy = float(surface["sun_energy"])
	if sky_mat != null:
		sky_mat.set_shader_parameter(&"underwater_blend", 0.0)


func _update_external_light_blocking(should_block: bool, delta: float) -> void:
	if not should_block:
		if _external_lights_blocked or not _masked_external_lights.is_empty():
			_restore_external_lights()
		_external_lights_blocked = false
		_external_light_scan_timer = 0.0
		return

	if not _external_lights_blocked:
		_external_lights_blocked = true
		_external_light_scan_timer = 0.5
		_apply_external_light_blocking()
		return

	_external_light_scan_timer -= delta
	if _external_light_scan_timer <= 0.0:
		_external_light_scan_timer = 0.5
		_apply_external_light_blocking()


func _apply_external_light_blocking() -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var root_node: Node = tree.current_scene if tree.current_scene != null else tree.root
	if root_node == null:
		return
	_mask_non_water_lights_recursive(root_node)


func _mask_non_water_lights_recursive(node: Node) -> void:
	if node is WaterLightInfluence:
		return
	if node is Light3D and not (node is DirectionalLight3D):
		var light: Light3D = node as Light3D
		var id: int = light.get_instance_id()
		if not _masked_external_lights.has(id):
			_masked_external_lights[id] = {
				"node": light,
				"mask": light.light_cull_mask,
			}
		if light.light_cull_mask != 0:
			light.light_cull_mask = 0

	for child: Node in node.get_children():
		_mask_non_water_lights_recursive(child)


func _restore_external_lights() -> void:
	for id: Variant in _masked_external_lights.keys():
		var info: Dictionary = _masked_external_lights[id] as Dictionary
		var light: Light3D = info.get("node", null) as Light3D
		if is_instance_valid(light):
			light.light_cull_mask = int(info.get("mask", 0xFFFFF))
	_masked_external_lights.clear()
	_external_lights_blocked = false
