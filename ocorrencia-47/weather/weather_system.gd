class_name WeatherSystem
extends Node3D
## Controle de estados climáticos simples (Dia, Noite, Chuva) com céu procedural, Fog e iluminação.

signal weather_changed(new_state: WeatherState, state_name: String)
signal solar_time_updated(time_normalized: float, sun_direction: Vector3, day_count: int)
signal day_passed(new_day_count: int)

enum WeatherState {
	DAY = 0,
	NIGHT = 1,
	RAIN = 2,
}

const SKY_SHADER: Shader = preload("res://weather/sky_procedural.gdshader")

@export var current_weather: WeatherState = WeatherState.DAY:
	set(value):
		current_weather = value
		if is_inside_tree() and not _suppress_weather_setter:
			_sync_solar_time_with_weather(value)
			_apply_target_weather(value, false)

@export var night_rain_override: bool = false:
	set(value):
		night_rain_override = value
		if is_inside_tree() and not _suppress_weather_setter:
			if value:
				_sync_solar_time_with_weather(current_weather)
			_apply_target_weather(current_weather, false)

@export var transition_speed: float = 2.8
@export var rain_height_offset: float = 13.0

@export_group("Solar Cycle")
@export var cycle_data: WeatherCycleData = null
@export var solar_clock_enabled: bool = true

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
var _fallback_cycle_data: WeatherCycleData = null
var _time_of_day: float = 0.25
var _day_count: int = 0
var _sun_direction: Vector3 = Vector3.RIGHT
var _simulation_paused: bool = false
var _suppress_weather_setter: bool = false


func _ready() -> void:
	process_priority = -5
	_setup_runtime_resources()
	_initialize_solar_clock()
	_apply_target_weather(current_weather, true)
	solar_time_updated.emit(_time_of_day, _sun_direction, _day_count)


func _process(delta: float) -> void:
	if _target_preset.is_empty():
		_target_preset = _get_effective_preset(current_weather)
	if _current_surface.is_empty():
		_current_surface = _target_preset.duplicate(true)

	if solar_clock_enabled and not _is_clock_paused() and delta > 0.0:
		_advance_solar_clock(delta)

	var alpha: float = 1.0 - exp(-transition_speed * delta)
	_interpolate_surface_state(alpha)
	_apply_sky_and_light_surface()

	if water_atmosphere == null:
		_apply_environment_surface_fallback()


func set_weather(new_state: WeatherState, immediate: bool = false) -> void:
	var changed: bool = current_weather != new_state
	_suppress_weather_setter = true
	current_weather = new_state
	_suppress_weather_setter = false
	_sync_solar_time_with_weather(new_state)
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
	_suppress_weather_setter = true
	night_rain_override = enabled
	if enabled and current_weather == WeatherState.DAY:
		current_weather = WeatherState.RAIN
	_suppress_weather_setter = false
	if enabled:
		_sync_solar_time_with_weather(current_weather)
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


func get_time_of_day() -> float:
	return _time_of_day


func get_hour_24() -> float:
	return _time_of_day * 24.0


func get_day_count() -> int:
	return _day_count


func get_sun_direction() -> Vector3:
	return _sun_direction


func is_daytime() -> bool:
	return _time_of_day >= 0.25 and _time_of_day < 0.75


func set_time_of_day(value: float) -> void:
	_time_of_day = WeatherCycleData.normalize_time(value)
	_sun_direction = _compute_sun_direction(_time_of_day)
	_apply_solar_light_orientation()
	if _current_surface.is_empty():
		_apply_solar_uniforms(_sample_solar_palette())
	else:
		_apply_sky_and_light_surface()
	solar_time_updated.emit(_time_of_day, _sun_direction, _day_count)


func get_cycle_data() -> WeatherCycleData:
	return _get_effective_cycle_data()


func set_simulation_paused(paused: bool) -> void:
	_simulation_paused = paused


func is_simulation_paused() -> bool:
	return _is_clock_paused()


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

	var solar: Dictionary = _sample_solar_palette()

	if sun_light != null:
		_apply_solar_light_orientation()
		var base_light_col: Color = _current_surface["sun_color"] as Color
		var allow_solar_tint: bool = (current_weather == WeatherState.DAY) and not night_rain_override
		var day_light_blend: float = (
			smoothstep(-0.08, 0.02, _sun_direction.y) * (1.0 - float(solar["rain_weight"]))
			if allow_solar_tint
			else 0.0
		)
		sun_light.light_color = base_light_col.lerp(solar["core_color"] as Color, day_light_blend)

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
		_apply_solar_uniforms(solar)


func _sample_solar_palette() -> Dictionary:
	var data: WeatherCycleData = _get_effective_cycle_data()
	var twilight_fade: float = smoothstep(-0.12, 0.0, _sun_direction.y)
	var raw_sunset: float = clampf(
		data.sample_curve_safe(data.sunset_weight_curve, clampf(_sun_direction.y, 0.0, 1.0), 0.0),
		0.0,
		1.0
	)
	var is_rain_mode: bool = (current_weather == WeatherState.RAIN) or night_rain_override
	var rain_weight: float = 1.0 if is_rain_mode else 0.0
	var eff_sunset_weight: float = clampf(raw_sunset * twilight_fade * lerpf(1.0, 0.35, rain_weight), 0.0, 1.0)

	var core_col: Color = data.sample_gradient_safe(
		data.core_color_gradient, _time_of_day, Color(0.89, 0.93, 0.98, 1.0)
	)
	var horizon_col: Color = data.sample_gradient_safe(
		data.horizon_tint_gradient, _time_of_day, Color(0.46, 0.55, 0.63, 1.0)
	)
	var upper_lift_col: Color = data.sample_gradient_safe(
		data.upper_lift_color_gradient, _time_of_day, Color(0.94, 0.97, 1.0, 1.0)
	)
	var cloud_min_col: Color = data.sample_gradient_safe(
		data.cloud_tint_min_gradient, _time_of_day, Color(0.48, 0.57, 0.65, 1.0)
	)
	var cloud_max_col: Color = data.sample_gradient_safe(
		data.cloud_tint_max_gradient, _time_of_day, Color(0.78, 0.84, 0.89, 1.0)
	)

	if rain_weight > 0.0:
		var desat_t: float = 0.65 * rain_weight
		horizon_col = _desaturate_cool_rain(horizon_col, desat_t)
		cloud_min_col = _desaturate_cool_rain(cloud_min_col, desat_t)
		cloud_max_col = _desaturate_cool_rain(cloud_max_col, desat_t)

	return {
		"sun_dir": _sun_direction,
		"core_color": core_col,
		"horizon_tint": horizon_col,
		"upper_lift_color": upper_lift_col,
		"cloud_tint_min": cloud_min_col,
		"cloud_tint_max": cloud_max_col,
		"sunset_weight": eff_sunset_weight,
		"rain_weight": rain_weight,
	}


func _apply_solar_uniforms(solar: Dictionary) -> void:
	if _runtime_sky_mat == null:
		return
	_runtime_sky_mat.set_shader_parameter(&"sun_dir", solar["sun_dir"] as Vector3)
	_runtime_sky_mat.set_shader_parameter(&"core_color", solar["core_color"] as Color)
	_runtime_sky_mat.set_shader_parameter(&"horizon_tint", solar["horizon_tint"] as Color)
	_runtime_sky_mat.set_shader_parameter(&"upper_lift_color", solar["upper_lift_color"] as Color)
	_runtime_sky_mat.set_shader_parameter(&"cloud_tint_min", solar["cloud_tint_min"] as Color)
	_runtime_sky_mat.set_shader_parameter(&"cloud_tint_max", solar["cloud_tint_max"] as Color)
	_runtime_sky_mat.set_shader_parameter(&"sunset_weight", float(solar["sunset_weight"]))
	_runtime_sky_mat.set_shader_parameter(&"rain_weight", float(solar["rain_weight"]))


func _desaturate_cool_rain(col: Color, amount: float) -> Color:
	var lum: float = col.r * 0.2126 + col.g * 0.7152 + col.b * 0.0722
	var cool_gray := Color(lum * 0.90, lum * 0.98, lum * 1.06, col.a)
	return col.lerp(cool_gray, clampf(amount, 0.0, 1.0))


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


func _get_effective_cycle_data() -> WeatherCycleData:
	if cycle_data != null:
		cycle_data.ensure_defaults()
		return cycle_data
	if _fallback_cycle_data == null:
		_fallback_cycle_data = WeatherCycleData.create_default()
	return _fallback_cycle_data


func _initialize_solar_clock() -> void:
	var data: WeatherCycleData = _get_effective_cycle_data()
	var starts_night: bool = night_rain_override or current_weather == WeatherState.NIGHT
	_time_of_day = data.pick_start_time(not starts_night, true)
	_day_count = 0
	_sun_direction = _compute_sun_direction(_time_of_day)


func _advance_solar_clock(delta: float) -> void:
	var duration: float = _get_effective_cycle_data().get_effective_duration()
	var raw_time: float = _time_of_day + (delta / duration)
	if raw_time >= 1.0:
		var wrapped_days: int = int(floor(raw_time))
		_time_of_day = WeatherCycleData.normalize_time(raw_time)
		for _i: int in range(wrapped_days):
			_day_count += 1
			day_passed.emit(_day_count)
	else:
		_time_of_day = raw_time
	_sun_direction = _compute_sun_direction(_time_of_day)
	solar_time_updated.emit(_time_of_day, _sun_direction, _day_count)


func _compute_sun_direction(time_normalized: float) -> Vector3:
	var data: WeatherCycleData = _get_effective_cycle_data()
	var hour_angle: float = (time_normalized - 0.25) * TAU
	var orbit_dir := Vector3(cos(hour_angle), sin(hour_angle), 0.0)
	var tilt_basis := Basis(Vector3.RIGHT, deg_to_rad(data.sun_orbit_tilt_degrees))
	var azimuth_basis := Basis(Vector3.UP, deg_to_rad(data.sun_orbit_azimuth_offset_degrees))
	return (azimuth_basis * (tilt_basis * orbit_dir)).normalized()


func _apply_solar_light_orientation() -> void:
	if sun_light == null:
		return
	# A mesma DirectionalLight3D é compartilhada entre Sol (dia) e Lua (noite):
	# quando sun_dir.y < 0, inverte-se a direção para manter o astro acima do horizonte.
	var celestial_dir: Vector3 = _sun_direction if _sun_direction.y >= 0.0 else -_sun_direction
	celestial_dir = celestial_dir.normalized()
	var up_vec: Vector3 = Vector3.UP if absf(celestial_dir.dot(Vector3.UP)) < 0.995 else Vector3.FORWARD
	sun_light.basis = Basis.looking_at(-celestial_dir, up_vec)


func _sync_solar_time_with_weather(state: WeatherState) -> void:
	var wants_night: bool = night_rain_override or state == WeatherState.NIGHT
	if wants_night and is_daytime():
		set_time_of_day(0.0)
	elif not wants_night and not is_daytime():
		set_time_of_day(0.50)


func _is_clock_paused() -> bool:
	return _simulation_paused or (get_tree() != null and get_tree().paused)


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
