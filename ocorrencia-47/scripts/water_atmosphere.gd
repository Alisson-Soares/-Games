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
@export var surface_fog_color: Color = Color(0.6, 0.72, 0.8, 1.0)
@export var surface_fog_density: float = 0.009
@export var surface_fog_sky_affect: float = 0.5
@export var surface_light_color: Color = Color.WHITE
@export var surface_light_energy: float = 1.2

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

	# Duplicate the Environment resource so underwater mutations never leak across scene reloads
	if world_environment != null and world_environment.environment != null:
		world_environment.environment = world_environment.environment.duplicate() as Environment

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


func _apply_underwater_visuals(depth_t: float) -> void:
	if world_environment != null and world_environment.environment != null:
		var env: Environment = world_environment.environment
		env.background_mode = Environment.BG_COLOR
		env.background_color = shallow_bg_color.lerp(deep_bg_color, depth_t)
		env.fog_light_color = shallow_fog_color.lerp(deep_fog_color, depth_t)
		env.fog_density = lerpf(shallow_fog_density, deep_fog_density, depth_t)
		env.fog_sky_affect = 1.0

	if sun_light != null:
		sun_light.light_energy = lerpf(shallow_light_energy, deep_light_energy, depth_t)
		sun_light.light_color = shallow_light_color.lerp(deep_light_color, depth_t)

	if underwater_tint_rect != null:
		var base_alpha: float = lerpf(0.16, 0.28, depth_t) + _splash_pulse * 0.22
		underwater_tint_rect.color = Color(0.03, 0.24, 0.32, clampf(base_alpha, 0.0, 0.55))


func _apply_surface_visuals() -> void:
	if world_environment != null and world_environment.environment != null:
		var env: Environment = world_environment.environment
		env.background_mode = surface_bg_mode
		env.background_color = surface_bg_color
		env.fog_light_color = surface_fog_color
		env.fog_density = surface_fog_density
		env.fog_sky_affect = surface_fog_sky_affect

	if sun_light != null:
		sun_light.light_energy = surface_light_energy
		sun_light.light_color = surface_light_color

	if underwater_tint_rect != null:
		underwater_tint_rect.color = Color(0.16, 0.44, 0.54, _splash_pulse * 0.18)
