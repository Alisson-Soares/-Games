class_name WaterAtmosphere
extends Node
## Transição visual e atmosférica entre superfície e ambiente submerso por faixa de profundidade.

@export var transition_speed: float = 6.5

var _world_env: WorldEnvironment = null
var _sun: DirectionalLight3D = null
var _ocean: Ocean = null
var _env: Environment = null

var _surface_bg_color: Color = Color(0.15, 0.2, 0.25, 1.0)
var _surface_ambient_color: Color = Color(0.24, 0.3, 0.36, 1.0)
var _surface_ambient_energy: float = 0.65
var _surface_fog_color: Color = Color(0.15, 0.2, 0.25, 1.0)
var _surface_fog_density: float = 0.012
var _surface_sun_energy: float = 1.0

var _underwater_blend: float = 0.0


func _ready() -> void:
	_world_env = get_node_or_null(NodePath("../WorldEnvironment")) as WorldEnvironment
	_sun = get_node_or_null(NodePath("../DirectionalLight3D")) as DirectionalLight3D
	_ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean

	if _world_env != null and _world_env.environment != null:
		_env = _world_env.environment.duplicate() as Environment
		_world_env.environment = _env
		_surface_bg_color = _env.background_color
		_surface_ambient_color = _env.ambient_light_color
		_surface_ambient_energy = _env.ambient_light_energy
		_surface_fog_color = _env.fog_light_color
		_surface_fog_density = _env.fog_density

	if _sun != null:
		_surface_sun_energy = _sun.light_energy


func _process(delta: float) -> void:
	if _env == null:
		return
	if _ocean == null or not is_instance_valid(_ocean):
		_ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean
	if _ocean == null:
		return

	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null:
		return

	var cam_pos: Vector3 = cam.global_position
	var water_y: float = _ocean.get_wave_height(cam_pos)
	var inside_boat_mask: bool = _ocean.is_point_blocked_by_boat(cam_pos)
	var submersion_m: float = maxf(water_y - cam_pos.y, 0.0) if not inside_boat_mask else 0.0
	var target_blend: float = 1.0 if submersion_m > 0.02 else 0.0

	var alpha: float = 1.0 - exp(-transition_speed * delta)
	_underwater_blend = lerpf(_underwater_blend, target_blend, alpha)

	if _underwater_blend <= 0.005:
		_apply_surface_environment()
		return

	var col_depth: float = maxf(-cam_pos.y, submersion_m)
	var target_fog_col: Color
	var target_fog_density: float
	var target_ambient_col: Color
	var target_ambient_energy: float
	var target_sun_energy: float

	if col_depth <= 15.0:
		var t_s: float = clampf(col_depth / 15.0, 0.0, 1.0)
		target_fog_col = Color(0.06, 0.14, 0.17, 1.0).lerp(Color(0.035, 0.09, 0.13, 1.0), t_s)
		target_fog_density = lerpf(0.028, 0.036, t_s)
		target_ambient_col = Color(0.16, 0.25, 0.28, 1.0).lerp(Color(0.11, 0.19, 0.24, 1.0), t_s)
		target_ambient_energy = lerpf(0.50, 0.34, t_s)
		target_sun_energy = lerpf(_surface_sun_energy * 0.70, _surface_sun_energy * 0.42, t_s)
	elif col_depth <= 50.0:
		var t_o: float = clampf((col_depth - 15.0) / 35.0, 0.0, 1.0)
		target_fog_col = Color(0.035, 0.09, 0.13, 1.0).lerp(Color(0.015, 0.035, 0.065, 1.0), t_o)
		target_fog_density = lerpf(0.036, 0.052, t_o)
		target_ambient_col = Color(0.11, 0.19, 0.24, 1.0).lerp(Color(0.05, 0.09, 0.14, 1.0), t_o)
		target_ambient_energy = lerpf(0.34, 0.14, t_o)
		target_sun_energy = lerpf(_surface_sun_energy * 0.42, _surface_sun_energy * 0.12, t_o)
	else:
		var t_a: float = clampf((col_depth - 50.0) / 75.0, 0.0, 1.0)
		target_fog_col = Color(0.015, 0.035, 0.065, 1.0).lerp(Color(0.004, 0.008, 0.018, 1.0), t_a)
		target_fog_density = lerpf(0.052, 0.075, t_a)
		target_ambient_col = Color(0.05, 0.09, 0.14, 1.0).lerp(Color(0.015, 0.025, 0.045, 1.0), t_a)
		target_ambient_energy = lerpf(0.14, 0.035, t_a)
		target_sun_energy = lerpf(_surface_sun_energy * 0.12, _surface_sun_energy * 0.015, t_a)

	_env.background_color = _surface_bg_color.lerp(target_fog_col, _underwater_blend)
	_env.fog_light_color = _surface_fog_color.lerp(target_fog_col, _underwater_blend)
	_env.fog_density = lerpf(_surface_fog_density, target_fog_density, _underwater_blend)
	_env.ambient_light_color = _surface_ambient_color.lerp(target_ambient_col, _underwater_blend)
	_env.ambient_light_energy = lerpf(_surface_ambient_energy, target_ambient_energy, _underwater_blend)
	if _sun != null:
		_sun.light_energy = lerpf(_surface_sun_energy, target_sun_energy, _underwater_blend)


func _apply_surface_environment() -> void:
	_env.background_color = _surface_bg_color
	_env.fog_light_color = _surface_fog_color
	_env.fog_density = _surface_fog_density
	_env.ambient_light_color = _surface_ambient_color
	_env.ambient_light_energy = _surface_ambient_energy
	if _sun != null:
		_sun.light_energy = _surface_sun_energy
