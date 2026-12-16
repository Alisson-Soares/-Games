class_name WeatherSystem
extends Node3D
## Controle de estados climáticos simples (Dia, Noite, Chuva) com céu procedural, Fog e iluminação.

signal weather_changed(new_state: WeatherState, state_name: String)

enum WeatherState {
	DAY = 0,
	NIGHT = 1,
	RAIN = 2,
}

const SKY_SHADER: Shader = preload("res://weather/sky_procedural.gdshader")

@export var current_weather: WeatherState = WeatherState.DAY:
	set(value):
		current_weather = value
		if is_inside_tree():
			_apply_target_weather(value, false)

@export var night_rain_override: bool = false:
	set(value):
		night_rain_override = value
		if is_inside_tree():
			_apply_target_weather(current_weather, false)

@export var transition_speed: float = 2.8
@export var rain_height_offset: float = 13.0

@onready var world_env: WorldEnvironment = $WorldEnvironment as WorldEnvironment
@onready var sun_light: DirectionalLight3D = $DirectionalLight3D as DirectionalLight3D
@onready var water_atmosphere: WaterAtmosphere = $WaterAtmosphere as WaterAtmosphere
@onready var rain_particles: GPUParticles3D = get_node_or_null(NodePath("RainParticles")) as GPUParticles3D

var _runtime_env: Environment = null
var _runtime_sky: Sky = null
var _runtime_sky_mat: ShaderMaterial = null
var _current_surface: Dictionary = {}
var _target_preset: Dictionary = {}
var _brightness: float = 1.0


func _ready() -> void:
	process_priority = -5
	_setup_runtime_resources()
	_apply_target_weather(current_weather, true)


func _process(delta: float) -> void:
	if _target_preset.is_empty():
		_target_preset = _get_effective_preset(current_weather)
	if _current_surface.is_empty():
		_current_surface = _target_preset.duplicate(true)

	var alpha: float = 1.0 - exp(-transition_speed * delta)
	_interpolate_surface_state(alpha)
	_apply_sky_and_light_surface()

	if water_atmosphere == null:
		_apply_environment_surface_fallback()


func set_weather(new_state: WeatherState, immediate: bool = false) -> void:
	var changed: bool = current_weather != new_state
	current_weather = new_state
	_apply_target_weather(new_state, immediate)
	if changed or immediate:
		weather_changed.emit(new_state, get_weather_name(new_state))


func cycle_weather(immediate: bool = false) -> WeatherState:
	var next_idx: int = (int(current_weather) + 1) % 3
	var next_state: WeatherState = next_idx as WeatherState
	set_weather(next_state, immediate)
	return next_state


func get_weather_name(state: WeatherState = current_weather) -> String:
	if night_rain_override and (state == WeatherState.RAIN or state == WeatherState.NIGHT):
		return LocalizationManager.t("weather.rain_night")
	match state:
		WeatherState.DAY:
			return LocalizationManager.t("weather.day")
		WeatherState.NIGHT:
			return LocalizationManager.t("weather.night")
		WeatherState.RAIN:
			return LocalizationManager.t("weather.rain")
		_:
			return LocalizationManager.t("weather.day")


func set_night_rain_override(enabled: bool, immediate: bool = false) -> void:
	night_rain_override = enabled
	if enabled and current_weather == WeatherState.DAY:
		current_weather = WeatherState.RAIN
	_apply_target_weather(current_weather, immediate)
	weather_changed.emit(current_weather, get_weather_name(current_weather))


func set_brightness(value: float) -> void:
	_brightness = clampf(value, 0.65, 1.50)
	if _runtime_env != null:
		_runtime_env.adjustment_enabled = true
		_runtime_env.adjustment_brightness = _brightness


func get_brightness() -> float:
	return _brightness


func get_fear_climate_profile() -> StringName:
	if night_rain_override and (current_weather == WeatherState.RAIN or current_weather == WeatherState.NIGHT):
		return &"rain_night"
	match current_weather:
		WeatherState.RAIN:
			return &"rain_day"
		WeatherState.NIGHT:
			return &"night_clear"
		_:
			return &"cloudy"


func set_ocean(target_ocean: Ocean) -> void:
	if water_atmosphere != null:
		water_atmosphere.set_ocean(target_ocean)


func get_surface_atmosphere_state() -> Dictionary:
	if _current_surface.is_empty():
		return _get_preset(current_weather)
	return _current_surface


func get_runtime_environment() -> Environment:
	return _runtime_env


func get_sky_material() -> ShaderMaterial:
	return _runtime_sky_mat


func get_sun_light() -> DirectionalLight3D:
	return sun_light


func update_rain_particles(cam_pos: Vector3, underwater_blend: float) -> void:
	if rain_particles == null:
		return
	var rain_strength: float = float(_current_surface.get("rain_strength", 0.0))
	var active_surface: bool = underwater_blend < 0.25
	rain_particles.global_position = cam_pos + Vector3(0.0, rain_height_offset, 0.0)
	rain_particles.emitting = rain_strength > 0.25 and active_surface
	rain_particles.visible = rain_strength > 0.05 and underwater_blend < 0.5


func _setup_runtime_resources() -> void:
	if world_env != null:
		if world_env.environment != null:
			_runtime_env = world_env.environment.duplicate() as Environment
		else:
			_runtime_env = Environment.new()

		_runtime_env.background_mode = Environment.BG_SKY
		_runtime_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_runtime_env.ambient_light_sky_contribution = 0.0
		_runtime_env.fog_enabled = true
		_runtime_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		_runtime_env.adjustment_enabled = true
		_runtime_env.adjustment_brightness = _brightness

		if _runtime_env.sky != null:
			_runtime_sky = _runtime_env.sky.duplicate() as Sky
		else:
			_runtime_sky = Sky.new()

		if _runtime_sky.sky_material is ShaderMaterial:
			_runtime_sky_mat = _runtime_sky.sky_material.duplicate() as ShaderMaterial
		else:
			_runtime_sky_mat = ShaderMaterial.new()
			_runtime_sky_mat.shader = SKY_SHADER

		_runtime_sky.sky_material = _runtime_sky_mat
		_runtime_env.sky = _runtime_sky
		world_env.environment = _runtime_env


func _apply_target_weather(state: WeatherState, immediate: bool) -> void:
	_target_preset = _get_effective_preset(state)
	if immediate or _current_surface.is_empty():
		_current_surface = _target_preset.duplicate(true)
	_apply_sky_and_light_surface()
	if water_atmosphere == null:
		_apply_environment_surface_fallback()


func _get_effective_preset(state: WeatherState) -> Dictionary:
	if night_rain_override and (state == WeatherState.RAIN or state == WeatherState.NIGHT):
		var night_p: Dictionary = _get_preset(WeatherState.NIGHT)
		var rain_p: Dictionary = _get_preset(WeatherState.RAIN)
		var combined: Dictionary = night_p.duplicate(true)
		combined["cloud_coverage"] = rain_p["cloud_coverage"]
		combined["cloud_density"] = rain_p["cloud_density"]
		combined["cloud_speed"] = rain_p["cloud_speed"]
		combined["celestial_intensity"] = 0.08
		combined["star_intensity"] = 0.0
		combined["fog_density"] = float(rain_p["fog_density"]) + 0.002
		combined["fog_sky_affect"] = rain_p["fog_sky_affect"]
		combined["rain_strength"] = 1.0
		return combined
	return _get_preset(state)


func _interpolate_surface_state(alpha: float) -> void:
	for key: String in _target_preset.keys():
		var target_val: Variant = _target_preset[key]
		var current_val: Variant = _current_surface.get(key, target_val)
		if target_val is Color and current_val is Color:
			_current_surface[key] = (current_val as Color).lerp(target_val as Color, alpha)
		elif target_val is Vector2 and current_val is Vector2:
			_current_surface[key] = (current_val as Vector2).lerp(target_val as Vector2, alpha)
		elif target_val is Vector3 and current_val is Vector3:
			var a_v: Vector3 = current_val as Vector3
			var b_v: Vector3 = target_val as Vector3
			if key == "sun_rotation_deg":
				_current_surface[key] = Vector3(
					lerpf(a_v.x, b_v.x, alpha),
					rad_to_deg(lerp_angle(deg_to_rad(a_v.y), deg_to_rad(b_v.y), alpha)),
					lerpf(a_v.z, b_v.z, alpha)
				)
			else:
				_current_surface[key] = a_v.lerp(b_v, alpha)
		elif (target_val is float or target_val is int) and (current_val is float or current_val is int):
			_current_surface[key] = lerpf(float(current_val), float(target_val), alpha)


func _apply_sky_and_light_surface() -> void:
	if _current_surface.is_empty():
		return

	if sun_light != null:
		sun_light.rotation_degrees = _current_surface["sun_rotation_deg"] as Vector3
		sun_light.light_color = _current_surface["sun_color"] as Color

	if _runtime_sky_mat != null:
		_runtime_sky_mat.set_shader_parameter(&"sky_top_color", _current_surface["sky_top_color"] as Color)
		_runtime_sky_mat.set_shader_parameter(&"sky_horizon_color", _current_surface["sky_horizon_color"] as Color)
		_runtime_sky_mat.set_shader_parameter(&"ground_bottom_color", _current_surface["ground_bottom_color"] as Color)
		_runtime_sky_mat.set_shader_parameter(&"cloud_color_lit", _current_surface["cloud_color_lit"] as Color)
		_runtime_sky_mat.set_shader_parameter(&"cloud_color_shadow", _current_surface["cloud_color_shadow"] as Color)
		_runtime_sky_mat.set_shader_parameter(&"cloud_coverage", float(_current_surface["cloud_coverage"]))
		_runtime_sky_mat.set_shader_parameter(&"cloud_density", float(_current_surface["cloud_density"]))
		_runtime_sky_mat.set_shader_parameter(&"cloud_softness", float(_current_surface["cloud_softness"]))
		_runtime_sky_mat.set_shader_parameter(&"cloud_scale", float(_current_surface["cloud_scale"]))
		_runtime_sky_mat.set_shader_parameter(&"cloud_speed", _current_surface["cloud_speed"] as Vector2)
		_runtime_sky_mat.set_shader_parameter(&"celestial_color", _current_surface["celestial_color"] as Color)
		_runtime_sky_mat.set_shader_parameter(&"celestial_intensity", float(_current_surface["celestial_intensity"]))
		_runtime_sky_mat.set_shader_parameter(&"star_intensity", float(_current_surface["star_intensity"]))
		_runtime_sky_mat.set_shader_parameter(&"horizon_haze_height", float(_current_surface["horizon_haze_height"]))


func _apply_environment_surface_fallback() -> void:
	if _runtime_env != null:
		var fog_col: Color = _current_surface["fog_color"] as Color
		_runtime_env.background_color = fog_col
		_runtime_env.fog_light_color = fog_col
		_runtime_env.fog_density = float(_current_surface["fog_density"])
		_runtime_env.fog_sky_affect = float(_current_surface["fog_sky_affect"])
		_runtime_env.ambient_light_color = _current_surface["ambient_color"] as Color
		_runtime_env.ambient_light_energy = float(_current_surface["ambient_energy"])
	if sun_light != null:
		sun_light.light_energy = float(_current_surface["sun_energy"])


func _get_preset(state: WeatherState) -> Dictionary:
	match state:
		WeatherState.NIGHT:
			return {
				"sky_top_color": Color(0.018, 0.032, 0.058, 1.0),
				"sky_horizon_color": Color(0.055, 0.085, 0.125, 1.0),
				"ground_bottom_color": Color(0.012, 0.022, 0.038, 1.0),
				"cloud_color_lit": Color(0.14, 0.19, 0.27, 1.0),
				"cloud_color_shadow": Color(0.04, 0.06, 0.10, 1.0),
				"cloud_coverage": 0.36,
				"cloud_density": 0.68,
				"cloud_softness": 0.12,
				"cloud_scale": 1.5,
				"cloud_speed": Vector2(0.009, 0.004),
				"celestial_color": Color(0.66, 0.78, 0.94, 1.0),
				"celestial_intensity": 0.62,
				"star_intensity": 0.48,
				"horizon_haze_height": 0.24,
				"sun_rotation_deg": Vector3(-30.0, 135.0, 0.0),
				"sun_color": Color(0.55, 0.68, 0.88, 1.0),
				"sun_energy": 0.26,
				"ambient_color": Color(0.08, 0.12, 0.18, 1.0),
				"ambient_energy": 0.28,
				"fog_color": Color(0.045, 0.072, 0.105, 1.0),
				"fog_density": 0.013,
				"fog_sky_affect": 0.65,
				"rain_strength": 0.0,
			}
		WeatherState.RAIN:
			return {
				"sky_top_color": Color(0.09, 0.12, 0.16, 1.0),
				"sky_horizon_color": Color(0.20, 0.25, 0.29, 1.0),
				"ground_bottom_color": Color(0.05, 0.08, 0.11, 1.0),
				"cloud_color_lit": Color(0.27, 0.32, 0.37, 1.0),
				"cloud_color_shadow": Color(0.11, 0.14, 0.18, 1.0),
				"cloud_coverage": 0.88,
				"cloud_density": 0.96,
				"cloud_softness": 0.09,
				"cloud_scale": 1.9,
				"cloud_speed": Vector2(0.032, 0.014),
				"celestial_color": Color(0.55, 0.62, 0.68, 1.0),
				"celestial_intensity": 0.12,
				"star_intensity": 0.0,
				"horizon_haze_height": 0.30,
				"sun_rotation_deg": Vector3(-52.0, -18.0, 0.0),
				"sun_color": Color(0.62, 0.70, 0.78, 1.0),
				"sun_energy": 0.42,
				"ambient_color": Color(0.18, 0.23, 0.28, 1.0),
				"ambient_energy": 0.48,
				"fog_color": Color(0.18, 0.23, 0.27, 1.0),
				"fog_density": 0.019,
				"fog_sky_affect": 0.78,
				"rain_strength": 1.0,
			}
		_:
			return {
				"sky_top_color": Color(0.24, 0.34, 0.43, 1.0),
				"sky_horizon_color": Color(0.46, 0.54, 0.59, 1.0),
				"ground_bottom_color": Color(0.10, 0.16, 0.21, 1.0),
				"cloud_color_lit": Color(0.76, 0.81, 0.84, 1.0),
				"cloud_color_shadow": Color(0.36, 0.43, 0.49, 1.0),
				"cloud_coverage": 0.44,
				"cloud_density": 0.78,
				"cloud_softness": 0.11,
				"cloud_scale": 1.6,
				"cloud_speed": Vector2(0.012, 0.005),
				"celestial_color": Color(0.92, 0.94, 0.90, 1.0),
				"celestial_intensity": 0.55,
				"star_intensity": 0.0,
				"horizon_haze_height": 0.20,
				"sun_rotation_deg": Vector3(-42.0, -32.0, 0.0),
				"sun_color": Color(0.88, 0.92, 0.96, 1.0),
				"sun_energy": 1.05,
				"ambient_color": Color(0.34, 0.42, 0.48, 1.0),
				"ambient_energy": 0.72,
				"fog_color": Color(0.42, 0.50, 0.55, 1.0),
				"fog_density": 0.0085,
				"fog_sky_affect": 0.55,
				"rain_strength": 0.0,
			}
