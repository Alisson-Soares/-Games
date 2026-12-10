extends Node
class_name WaterAtmosphere

signal submersion_changed(is_underwater: bool)

@export var ocean: Node3D
@export var camera_controller: Node3D
@export var world_environment: WorldEnvironment
@export var sun_light: DirectionalLight3D
@export var marine_snow: GPUParticles3D
@export var underwater_tint_rect: ColorRect

@export_group("Surface Baseline")
@export var surface_bg_mode: Environment.BGMode = Environment.BG_SKY
@export var surface_bg_color: Color = Color.BLACK
@export var surface_sky_top_color: Color = Color(0.22, 0.48, 0.74, 1.0)
@export var surface_sky_horizon_color: Color = Color(0.64, 0.77, 0.85, 1.0)
@export var surface_ground_bottom_color: Color = Color(0.08, 0.16, 0.24, 1.0)
@export var surface_ground_horizon_color: Color = Color(0.45, 0.58, 0.68, 1.0)
@export var surface_fog_color: Color = Color(0.62, 0.75, 0.84, 1.0)
@export var surface_fog_begin: float = 32.0
@export var surface_fog_end: float = 115.0
@export var surface_fog_curve: float = 1.15
@export var surface_fog_max_density: float = 0.96
@export var surface_fog_density: float = 0.009
@export var surface_fog_sky_affect: float = 0.65
@export var surface_light_color: Color = Color.WHITE
@export var surface_light_energy: float = 1.2
@export var surface_ambient_energy: float = 1.0
@export var underwater_light_scale: float = 1.0

@export_group("Transition & Depth Visuals")
@export var surface_hysteresis: float = 0.04
@export var max_depth_fade: float = 25.0
@export var splash_decay_speed: float = 3.2
@export var shallow_bg_color: Color = Color(0.03, 0.22, 0.30, 1.0)
@export var deep_bg_color: Color = Color(0.01, 0.06, 0.11, 1.0)
@export var shallow_fog_color: Color = Color(0.05, 0.32, 0.40, 1.0)
@export var deep_fog_color: Color = Color(0.01, 0.09, 0.16, 1.0)
@export var shallow_fog_density: float = 0.065
@export var deep_fog_density: float = 0.115
@export var shallow_light_color: Color = Color(0.45, 0.82, 0.92, 1.0)
@export var deep_light_color: Color = Color(0.18, 0.42, 0.56, 1.0)
@export var shallow_light_energy: float = 0.65
@export var deep_light_energy: float = 0.16

var is_underwater: bool = false
var _splash_pulse: float = 0.0
var _sky_mat: ProceduralSkyMaterial


func _ready() -> void:
	# Run after CameraRig (10) so atmosphere matches exact rendered camera position
	process_physics_priority = 20

	if ocean == null:
		ocean = get_node_or_null("../Ocean") as Node3D
	if camera_controller == null:
		camera_controller = get_node_or_null("../CameraRig") as Node3D
	if world_environment == null:
		world_environment = get_node_or_null("../WorldEnvironment") as WorldEnvironment
	if sun_light == null:
		sun_light = get_node_or_null("../DirectionalLight3D") as DirectionalLight3D
	if marine_snow == null:
		marine_snow = get_node_or_null("../CameraRig/MarineSnow") as GPUParticles3D
	if underwater_tint_rect == null:
		underwater_tint_rect = get_node_or_null("../OverlayLayer/UnderwaterTint") as ColorRect

	# Duplicate Environment, Sky, and SkyMaterial so runtime mutations never leak across scene reloads
	if world_environment != null and world_environment.environment != null:
		var dup_env := world_environment.environment.duplicate() as Environment
		if dup_env.sky != null:
			var dup_sky := dup_env.sky.duplicate() as Sky
			if dup_sky != null and dup_sky.sky_material != null:
				dup_sky.sky_material = dup_sky.sky_material.duplicate() as Material
				_sky_mat = dup_sky.sky_material as ProceduralSkyMaterial
			dup_env.sky = dup_sky
		world_environment.environment = dup_env

	is_underwater = false
	_splash_pulse = 0.0

	if marine_snow != null:
		marine_snow.emitting = false

	_apply_surface_visuals()

	if underwater_tint_rect != null:
		underwater_tint_rect.color = Color(0.03, 0.24, 0.32, 0.0)


func _physics_process(delta: float) -> void:
	if ocean == null or not ocean.has_method("get_wave_height") or camera_controller == null:
		return

	var cam: Camera3D = null
	if camera_controller.has_method("get_camera"):
		cam = camera_controller.get_camera()
	var cam_pos: Vector3 = cam.global_position if cam != null else camera_controller.global_position
	var wave_y: float = ocean.get_wave_height(cam_pos.x, cam_pos.z)

	var next_underwater: bool = is_underwater
	if not is_underwater and cam_pos.y < wave_y - surface_hysteresis:
		next_underwater = true
	elif is_underwater and cam_pos.y > wave_y + surface_hysteresis:
		next_underwater = false

	if next_underwater != is_underwater:
		is_underwater = next_underwater
		_splash_pulse = 1.0
		if marine_snow != null:
			marine_snow.emitting = is_underwater
		submersion_changed.emit(is_underwater)

	_splash_pulse = maxf(0.0, _splash_pulse - splash_decay_speed * delta)

	if is_underwater:
		var depth: float = maxf(0.0, wave_y - cam_pos.y)
		var depth_t: float = clampf(depth / maxf(max_depth_fade, 0.1), 0.0, 1.0)
		_apply_underwater_visuals(depth_t)
	else:
		_apply_surface_visuals()


func apply_weather_profile(profile: Dictionary) -> void:
	if profile.has("sky_top_color"):
		surface_sky_top_color = profile["sky_top_color"] as Color
	if profile.has("sky_horizon_color"):
		surface_sky_horizon_color = profile["sky_horizon_color"] as Color
	if profile.has("ground_bottom_color"):
		surface_ground_bottom_color = profile["ground_bottom_color"] as Color
	if profile.has("ground_horizon_color"):
		surface_ground_horizon_color = profile["ground_horizon_color"] as Color
	if profile.has("fog_color"):
		surface_fog_color = profile["fog_color"] as Color
	if profile.has("fog_begin"):
		surface_fog_begin = float(profile["fog_begin"])
	if profile.has("fog_end"):
		surface_fog_end = float(profile["fog_end"])
	if profile.has("fog_curve"):
		surface_fog_curve = float(profile["fog_curve"])
	if profile.has("fog_max_density"):
		surface_fog_max_density = float(profile["fog_max_density"])
	if profile.has("fog_sky_affect"):
		surface_fog_sky_affect = float(profile["fog_sky_affect"])
	if profile.has("light_color"):
		surface_light_color = profile["light_color"] as Color
	if profile.has("light_energy"):
		surface_light_energy = float(profile["light_energy"])
	if profile.has("ambient_energy"):
		surface_ambient_energy = float(profile["ambient_energy"])
	if profile.has("underwater_light_scale"):
		underwater_light_scale = clampf(float(profile["underwater_light_scale"]), 0.35, 1.2)

	if camera_controller != null and camera_controller.has_method("get_camera"):
		var cam: Camera3D = camera_controller.get_camera()
		if cam != null:
			cam.far = clampf(surface_fog_end + 85.0, 175.0, 400.0)

	if not is_underwater:
		_apply_surface_visuals()


func _apply_underwater_visuals(depth_t: float) -> void:
	var surface_dim: float = lerpf(0.72, 1.0, clampf(underwater_light_scale, 0.0, 1.0))
	var shallow_bg_scaled: Color = shallow_bg_color * Color(surface_dim, surface_dim, lerpf(0.84, 1.0, underwater_light_scale), 1.0)
	var shallow_fog_scaled: Color = shallow_fog_color * Color(surface_dim, surface_dim, lerpf(0.86, 1.0, underwater_light_scale), 1.0)

	if world_environment != null and world_environment.environment != null:
		var env: Environment = world_environment.environment
		env.background_mode = Environment.BG_COLOR
		env.background_color = shallow_bg_scaled.lerp(deep_bg_color, depth_t)
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_light_color = shallow_fog_scaled.lerp(deep_fog_color, depth_t)
		env.fog_density = lerpf(shallow_fog_density, deep_fog_density, depth_t)
		env.fog_sky_affect = 1.0
		env.ambient_light_sky_contribution = 1.0

	if sun_light != null:
		sun_light.light_energy = lerpf(shallow_light_energy * underwater_light_scale, deep_light_energy, depth_t)
		sun_light.light_color = shallow_light_color.lerp(deep_light_color, depth_t)

	if underwater_tint_rect != null:
		var base_alpha: float = lerpf(0.16, 0.28, depth_t) + _splash_pulse * 0.22
		underwater_tint_rect.color = Color(0.03, 0.24, 0.32, clampf(base_alpha, 0.0, 0.55))


func _apply_surface_visuals() -> void:
	if world_environment != null and world_environment.environment != null:
		var env: Environment = world_environment.environment
		env.background_mode = surface_bg_mode
		env.background_color = surface_bg_color
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = surface_fog_color
		env.fog_density = surface_fog_max_density
		env.fog_depth_begin = surface_fog_begin
		env.fog_depth_end = maxf(surface_fog_end, surface_fog_begin + 10.0)
		env.fog_depth_curve = surface_fog_curve
		env.fog_sky_affect = surface_fog_sky_affect
		env.ambient_light_sky_contribution = surface_ambient_energy

	if _sky_mat != null:
		_sky_mat.sky_top_color = surface_sky_top_color
		_sky_mat.sky_horizon_color = surface_sky_horizon_color
		_sky_mat.ground_bottom_color = surface_ground_bottom_color
		_sky_mat.ground_horizon_color = surface_ground_horizon_color

	if sun_light != null:
		sun_light.light_energy = surface_light_energy
		sun_light.light_color = surface_light_color

	if underwater_tint_rect != null:
		underwater_tint_rect.color = Color(0.16, 0.44, 0.54, _splash_pulse * 0.18)
