class_name WeatherSystem
extends Node3D
## Controle de estados climáticos simples (Dia, Noite, Chuva) com céu procedural, Fog e iluminação.

signal weather_changed(new_state: WeatherState, state_name: String)
signal solar_time_updated(time_normalized: float, sun_direction: Vector3, day_count: int)
signal day_passed(new_day_count: int)
signal rare_event_started(event_type: int, day_count: int)
signal rare_event_ended(event_type: int, day_count: int)

enum WeatherState {
	DAY = 0,
	NIGHT = 1,
	RAIN = 2,
}

enum RareEventType {
	NONE = 0,
	SOLAR_ECLIPSE = 1,
	BLOOD_MOON = 2,
}

const SKY_SHADER: Shader = preload("res://weather/sky_procedural.gdshader")
const DEFAULT_ADJUSTMENT_CONTRAST: float = 1.06
const DEFAULT_ADJUSTMENT_SATURATION: float = 0.88
const INVALID_NIGHT_ID: int = -999999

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

@export_group("Rain Layers")
@export var rain_wind_dir: Vector3 = Vector3(0.24, -1.0, 0.14)
@export var rain_near_height_offset: float = 10.0
@export var rain_spray_height_offset: float = 0.55
@export var rain_near_inner_radius_open: float = 1.45
@export var rain_near_inner_radius_cabin: float = 3.0
@export var rain_spray_inner_radius_open: float = 4.5
@export var rain_spray_inner_radius_cabin: float = 6.2

@export_group("Solar Cycle")
@export var cycle_data: WeatherCycleData = null
@export var solar_clock_enabled: bool = true

@export_group("Rare Events")
@export var persist_rare_event_timers: bool = true
@export var rare_event_state_path: String = "user://weather_cycle_state.cfg"

@export_group("Debug Overrides")
@export_range(0.0, 240.0, 0.5) var debug_time_scale: float = 1.0:
	set(value):
		debug_time_scale = clampf(value, 0.0, 240.0)
@export_range(0.25, 2.0, 0.05) var debug_penumbra_darkness: float = 1.0:
	set(value):
		debug_penumbra_darkness = clampf(value, 0.25, 2.0)
		if is_inside_tree() and not _current_surface.is_empty():
			_apply_sky_and_light_surface()
			if water_atmosphere == null:
				_apply_environment_surface_fallback()

@onready var world_env: WorldEnvironment = $WorldEnvironment as WorldEnvironment
@onready var sun_light: DirectionalLight3D = $DirectionalLight3D as DirectionalLight3D
@onready var water_atmosphere: WaterAtmosphere = $WaterAtmosphere as WaterAtmosphere
@onready var rain_particles: GPUParticles3D = get_node_or_null(NodePath("RainParticles")) as GPUParticles3D
@onready var rain_near_particles: GPUParticles3D = get_node_or_null(NodePath("RainNearParticles")) as GPUParticles3D
@onready var rain_spray_particles: GPUParticles3D = get_node_or_null(NodePath("RainSprayParticles")) as GPUParticles3D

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
var _moon_direction: Vector3 = Vector3(0.0, 0.5, 0.866)
var _simulation_paused: bool = false
var _suppress_weather_setter: bool = false
var _surface_light_energy: float = 1.05
var _surface_ambient_energy: float = 0.68
var _surface_sky_contribution: float = 0.46
var _surface_ambient_color: Color = Color(0.34, 0.42, 0.48, 1.0)
var _surface_fog_color: Color = Color(0.42, 0.50, 0.55, 1.0)
var _surface_fog_density: float = 0.0085
var _surface_fog_sky_affect: float = 0.55
var _surface_fog_height: float = 1.2
var _surface_fog_height_density: float = 0.08
var _ocean: Ocean = null
var _surface_solar_color: Color = Color(0.89, 0.93, 0.98, 1.0)
var _surface_solar_horizon_color: Color = Color(0.40, 0.50, 0.59, 1.0)
var _surface_solar_intensity: float = 0.85
var _surface_moon_color: Color = Color(0.58, 0.72, 0.92, 1.0)
var _surface_moon_intensity: float = 0.0
var _surface_rain_weight: float = 0.0
var _rare_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _days_since_last_solar_eclipse: int = 0
var _days_since_last_blood_moon: int = 0
var _active_rare_event: int = RareEventType.NONE
var _forced_rare_event: int = RareEventType.NONE
var _scheduled_solar_eclipse_day_id: int = -1
var _scheduled_blood_moon_night_id: int = INVALID_NIGHT_ID
var _last_rolled_solar_day_id: int = -1
var _last_rolled_blood_night_id: int = INVALID_NIGHT_ID
var _last_rare_event_cycle_id: int = -1
var _blocked_solar_day_id: int = -1
var _blocked_blood_night_id: int = INVALID_NIGHT_ID
var _consumed_solar_eclipse_day_id: int = -1
var _solar_eclipse_weight: float = 0.0
var _blood_moon_weight: float = 0.0
var _surface_horizon_energy: float = 0.0
var _suppress_rare_event_autosave: bool = false
var _rain_far_mat: StandardMaterial3D = null
var _rain_near_mat: StandardMaterial3D = null
var _rain_spray_mat: StandardMaterial3D = null
var _rain_far_proc: ParticleProcessMaterial = null
var _rain_near_proc: ParticleProcessMaterial = null
var _rain_spray_proc: ParticleProcessMaterial = null
var _last_rain_submerged: bool = false
var _last_rain_in_cabin: bool = false
var _last_rain_water_y: float = 0.0


func _ready() -> void:
	process_priority = -5
	_rare_rng.randomize()
	_setup_runtime_resources()
	_initialize_solar_clock()
	_initialize_rare_events()
	_apply_target_weather(current_weather, true)
	solar_time_updated.emit(_time_of_day, _sun_direction, _day_count)


func _process(delta: float) -> void:
	if _target_preset.is_empty():
		_target_preset = _get_effective_preset(current_weather)
	if _current_surface.is_empty():
		_current_surface = _target_preset.duplicate(true)

	if solar_clock_enabled and not _is_clock_paused() and delta > 0.0:
		_advance_solar_clock(delta)
		_evaluate_rare_event_rolls()
		_moon_direction = _compute_moon_direction()
		_update_rare_event_weights()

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
	if new_state == WeatherState.NIGHT:
		_clear_solar_eclipse_only()
	elif new_state == WeatherState.DAY or (new_state == WeatherState.RAIN and not night_rain_override):
		_clear_blood_moon_only()
	_sync_solar_time_with_weather(new_state)
	_moon_direction = _compute_moon_direction()
	_update_rare_event_weights()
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
		_clear_solar_eclipse_only()
		_sync_solar_time_with_weather(current_weather)
	_moon_direction = _compute_moon_direction()
	_update_rare_event_weights()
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
	_ocean = target_ocean
	if water_atmosphere != null:
		water_atmosphere.set_ocean(target_ocean)
	if _ocean != null:
		_sync_ocean_celestial_lighting()


func get_surface_atmosphere_state() -> Dictionary:
	if _current_surface.is_empty():
		return _get_preset(current_weather)
	return _current_surface


func get_surface_light_energy() -> float:
	return _surface_light_energy


func get_surface_ambient_energy() -> float:
	return _surface_ambient_energy


func get_surface_sky_contribution() -> float:
	return _surface_sky_contribution


func get_surface_ambient_color() -> Color:
	return _surface_ambient_color


func get_surface_fog_color() -> Color:
	return _surface_fog_color


func get_surface_fog_density() -> float:
	return _surface_fog_density


func get_surface_fog_sky_affect() -> float:
	return _surface_fog_sky_affect


func get_surface_fog_height() -> float:
	return _surface_fog_height


func get_surface_fog_height_density() -> float:
	return _surface_fog_height_density


func get_surface_solar_color() -> Color:
	return _surface_solar_color


func get_surface_solar_horizon_color() -> Color:
	return _surface_solar_horizon_color


func get_surface_solar_intensity() -> float:
	return _surface_solar_intensity


func get_surface_moon_color() -> Color:
	return _surface_moon_color


func get_surface_moon_intensity() -> float:
	return _surface_moon_intensity


func get_surface_horizon_energy() -> float:
	return _surface_horizon_energy


func get_surface_rain_weight() -> float:
	return _surface_rain_weight


func set_debug_time_scale(scale: float) -> void:
	debug_time_scale = scale


func get_debug_time_scale() -> float:
	return debug_time_scale


func set_debug_penumbra_darkness(value: float) -> void:
	debug_penumbra_darkness = value


func get_debug_penumbra_darkness() -> float:
	return debug_penumbra_darkness


func reset_debug_overrides() -> void:
	debug_time_scale = 1.0
	debug_penumbra_darkness = 1.0
	if is_inside_tree() and not _current_surface.is_empty():
		_apply_sky_and_light_surface()
		if water_atmosphere == null:
			_apply_environment_surface_fallback()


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


func get_sun_direction_for_time(time_normalized: float) -> Vector3:
	return _compute_sun_direction(WeatherCycleData.normalize_time(time_normalized))


func get_moon_direction() -> Vector3:
	return _moon_direction


func get_moon_crossing_direction() -> Vector3:
	return _compute_moon_orbit_basis()["crossing_dir"] as Vector3


func get_sun_orbit_plane_normal() -> Vector3:
	return _compute_moon_orbit_basis()["sun_plane_normal"] as Vector3


func get_moon_orbit_plane_normal() -> Vector3:
	return _compute_moon_orbit_basis()["moon_plane_normal"] as Vector3


func get_moon_direction_for_theta(theta: float) -> Vector3:
	var basis: Dictionary = _compute_moon_orbit_basis()
	var crossing_dir: Vector3 = basis["crossing_dir"] as Vector3
	var moon_tangent: Vector3 = basis["moon_tangent"] as Vector3
	return (crossing_dir * cos(theta) + moon_tangent * sin(theta)).normalized()


func get_sun_moon_separation_degrees() -> float:
	return rad_to_deg(acos(clampf(_sun_direction.dot(_moon_direction), -1.0, 1.0)))


func are_sun_and_moon_overlapping() -> bool:
	if _sun_direction.y <= 0.0:
		return false
	var data: WeatherCycleData = _get_effective_cycle_data()
	return get_sun_moon_separation_degrees() <= maxf(data.moon_eclipse_overlap_start_degrees, 1.0)


func is_daytime() -> bool:
	return _time_of_day >= 0.25 and _time_of_day < 0.75


func set_time_of_day(value: float) -> void:
	_time_of_day = WeatherCycleData.normalize_time(value)
	_sun_direction = _compute_sun_direction(_time_of_day)
	_evaluate_rare_event_rolls()
	_moon_direction = _compute_moon_direction()
	_update_rare_event_weights()
	_apply_solar_light_orientation()
	if _current_surface.is_empty():
		var solar: Dictionary = _sample_solar_palette()
		_update_surface_atmosphere_state(solar)
		_apply_solar_uniforms(solar)
		_sync_ocean_celestial_lighting()
	else:
		_apply_sky_and_light_surface()
	solar_time_updated.emit(_time_of_day, _sun_direction, _day_count)


func get_cycle_data() -> WeatherCycleData:
	return _get_effective_cycle_data()


func set_simulation_paused(paused: bool) -> void:
	_simulation_paused = paused


func is_simulation_paused() -> bool:
	return _is_clock_paused()


func get_active_rare_event() -> int:
	return _active_rare_event


func get_solar_eclipse_weight() -> float:
	return _solar_eclipse_weight


func get_blood_moon_weight() -> float:
	return _blood_moon_weight


func get_days_since_last_solar_eclipse() -> int:
	return _days_since_last_solar_eclipse


func get_days_since_last_blood_moon() -> int:
	return _days_since_last_blood_moon


func is_solar_eclipse_eligible() -> bool:
	var data: WeatherCycleData = _get_effective_cycle_data()
	return _days_since_last_solar_eclipse >= maxi(data.solar_eclipse_min_cooldown_days, 1)


func is_blood_moon_eligible() -> bool:
	var data: WeatherCycleData = _get_effective_cycle_data()
	return _days_since_last_blood_moon >= maxi(data.blood_moon_min_cooldown_days, 1)


func set_days_since_last_solar_eclipse(days: int, persist_state: bool = true) -> void:
	_days_since_last_solar_eclipse = maxi(days, 0)
	if persist_state:
		_auto_save_rare_event_state()


func set_days_since_last_blood_moon(days: int, persist_state: bool = true) -> void:
	_days_since_last_blood_moon = maxi(days, 0)
	if persist_state:
		_auto_save_rare_event_state()


func advance_days(days: int, persist_state: bool = true) -> void:
	var count: int = maxi(days, 0)
	if count == 0:
		return
	var prev_suppress: bool = _suppress_rare_event_autosave
	if not persist_state:
		_suppress_rare_event_autosave = true
	for _i: int in range(count):
		_on_day_incremented()
	_evaluate_rare_event_rolls()
	_moon_direction = _compute_moon_direction()
	_update_rare_event_weights()
	if not _current_surface.is_empty():
		_apply_sky_and_light_surface()
	_suppress_rare_event_autosave = prev_suppress
	if persist_state:
		_auto_save_rare_event_state()
	solar_time_updated.emit(_time_of_day, _sun_direction, _day_count)


func force_solar_eclipse(enabled: bool, reset_cooldown: bool = false) -> void:
	if enabled:
		_clear_blood_moon_only()
		_forced_rare_event = RareEventType.SOLAR_ECLIPSE
		_scheduled_solar_eclipse_day_id = -1
		_blocked_blood_night_id = _day_count
		if reset_cooldown:
			_days_since_last_solar_eclipse = 0
			_last_rare_event_cycle_id = _day_count
			_auto_save_rare_event_state()
	else:
		_clear_solar_eclipse_only()
	_moon_direction = _compute_moon_direction()
	_update_rare_event_weights()
	if not _current_surface.is_empty():
		_apply_sky_and_light_surface()


func force_blood_moon(enabled: bool, reset_cooldown: bool = false) -> void:
	if enabled:
		_clear_solar_eclipse_only()
		_forced_rare_event = RareEventType.BLOOD_MOON
		_scheduled_blood_moon_night_id = INVALID_NIGHT_ID
		var night_id: int = _get_current_night_id()
		if night_id != INVALID_NIGHT_ID:
			_blocked_solar_day_id = night_id + 1
		if reset_cooldown:
			_days_since_last_blood_moon = 0
			_last_rare_event_cycle_id = night_id if night_id != INVALID_NIGHT_ID else _day_count
			_auto_save_rare_event_state()
	else:
		_clear_blood_moon_only()
	_moon_direction = _compute_moon_direction()
	_update_rare_event_weights()
	if not _current_surface.is_empty():
		_apply_sky_and_light_surface()


func clear_rare_event() -> void:
	_forced_rare_event = RareEventType.NONE
	_scheduled_solar_eclipse_day_id = -1
	_scheduled_blood_moon_night_id = INVALID_NIGHT_ID
	_moon_direction = _compute_moon_direction()
	_update_rare_event_weights()
	if not _current_surface.is_empty():
		_apply_sky_and_light_surface()


func set_rare_event_rng_seed(seed_value: int) -> void:
	_rare_rng.seed = seed_value


func get_rare_event_state() -> Dictionary:
	return {
		"day_count": _day_count,
		"days_since_last_solar_eclipse": _days_since_last_solar_eclipse,
		"days_since_last_blood_moon": _days_since_last_blood_moon,
		"last_rare_event_cycle_id": _last_rare_event_cycle_id,
		"blocked_solar_day_id": _blocked_solar_day_id,
		"blocked_blood_night_id": _blocked_blood_night_id,
	}


func apply_rare_event_state(state: Dictionary) -> void:
	_day_count = maxi(int(state.get("day_count", _day_count)), 0)
	_days_since_last_solar_eclipse = maxi(int(state.get("days_since_last_solar_eclipse", _days_since_last_solar_eclipse)), 0)
	_days_since_last_blood_moon = maxi(int(state.get("days_since_last_blood_moon", _days_since_last_blood_moon)), 0)
	_last_rare_event_cycle_id = int(state.get("last_rare_event_cycle_id", -1))
	_blocked_solar_day_id = int(state.get("blocked_solar_day_id", -1))
	_blocked_blood_night_id = int(state.get("blocked_blood_night_id", INVALID_NIGHT_ID))
	_moon_direction = _compute_moon_direction()
	_update_rare_event_weights()
	if not _current_surface.is_empty():
		_apply_sky_and_light_surface()


func save_rare_event_state(path: String = "") -> Error:
	var target_path: String = rare_event_state_path if path.is_empty() else path
	var cfg := ConfigFile.new()
	var st: Dictionary = get_rare_event_state()
	for key: String in st.keys():
		cfg.set_value("rare_events", key, st[key])
	return cfg.save(target_path)


func load_rare_event_state(path: String = "") -> Error:
	var target_path: String = rare_event_state_path if path.is_empty() else path
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(target_path)
	if err != OK:
		return err
	var state := {
		"day_count": maxi(int(cfg.get_value("rare_events", "day_count", _day_count)), 0),
		"days_since_last_solar_eclipse": maxi(int(cfg.get_value("rare_events", "days_since_last_solar_eclipse", 0)), 0),
		"days_since_last_blood_moon": maxi(int(cfg.get_value("rare_events", "days_since_last_blood_moon", 0)), 0),
		"last_rare_event_cycle_id": int(cfg.get_value("rare_events", "last_rare_event_cycle_id", -1)),
		"blocked_solar_day_id": int(cfg.get_value("rare_events", "blocked_solar_day_id", -1)),
		"blocked_blood_night_id": int(cfg.get_value("rare_events", "blocked_blood_night_id", INVALID_NIGHT_ID)),
	}
	apply_rare_event_state(state)
	return OK


func get_rain_layer_nodes() -> Array[GPUParticles3D]:
	var layers: Array[GPUParticles3D] = []
	if rain_particles != null:
		layers.append(rain_particles)
	if rain_near_particles != null:
		layers.append(rain_near_particles)
	if rain_spray_particles != null:
		layers.append(rain_spray_particles)
	return layers


func update_rain_particles(
	cam_pos: Vector3,
	underwater_blend: float,
	water_level_y: float = 0.0,
	inside_cabin: bool = false
) -> void:
	var resolved_water_y: float = water_level_y
	if _ocean != null and is_instance_valid(_ocean):
		resolved_water_y = _ocean.get_wave_height(cam_pos)

	var cam_in_cabin: bool = inside_cabin or (
		_ocean != null and is_instance_valid(_ocean) and _ocean.is_point_inside_cabin(cam_pos)
	)
	var blocked_by_boat: bool = cam_in_cabin or (
		_ocean != null and is_instance_valid(_ocean) and _ocean.is_point_blocked_by_boat(cam_pos)
	)
	var is_submerged: bool = (underwater_blend >= 0.25) or ((not blocked_by_boat) and (cam_pos.y < resolved_water_y - 0.02))

	_last_rain_submerged = is_submerged
	_last_rain_in_cabin = cam_in_cabin
	_last_rain_water_y = resolved_water_y

	var wind_n: Vector3 = _get_normalized_rain_wind()
	var inv_fall: float = maxf(-wind_n.y, 0.25)
	var drift_per_m := Vector3(wind_n.x / inv_fall, 0.0, wind_n.z / inv_fall)

	if rain_particles != null:
		rain_particles.global_position = cam_pos + Vector3(0.0, rain_height_offset, 0.0) - drift_per_m * rain_height_offset
	if rain_near_particles != null:
		rain_near_particles.global_position = cam_pos + Vector3(0.0, rain_near_height_offset, 0.0) - drift_per_m * rain_near_height_offset
	if rain_spray_particles != null:
		rain_spray_particles.global_position = Vector3(cam_pos.x, resolved_water_y + rain_spray_height_offset, cam_pos.z)

	if _rain_near_proc != null:
		_rain_near_proc.emission_ring_inner_radius = rain_near_inner_radius_cabin if cam_in_cabin else rain_near_inner_radius_open
	if _rain_spray_proc != null:
		_rain_spray_proc.emission_ring_inner_radius = rain_spray_inner_radius_cabin if cam_in_cabin else rain_spray_inner_radius_open

	_sync_rain_layers_visuals()


func _get_normalized_rain_wind() -> Vector3:
	var w: Vector3 = rain_wind_dir
	if w.y > -0.25:
		w.y = -1.0
	if w.length_squared() < 0.0001:
		return Vector3(0.24, -1.0, 0.14).normalized()
	return w.normalized()


func _setup_rain_layers() -> void:
	if rain_particles == null:
		rain_particles = GPUParticles3D.new()
		rain_particles.name = "RainParticles"
		add_child(rain_particles)
	if rain_near_particles == null:
		rain_near_particles = GPUParticles3D.new()
		rain_near_particles.name = "RainNearParticles"
		add_child(rain_near_particles)
	if rain_spray_particles == null:
		rain_spray_particles = GPUParticles3D.new()
		rain_spray_particles.name = "RainSprayParticles"
		add_child(rain_spray_particles)

	var wind_n: Vector3 = _get_normalized_rain_wind()
	var horiz_wind := Vector3(wind_n.x, 0.12, wind_n.z)
	if horiz_wind.length_squared() < 0.0001:
		horiz_wind = Vector3(0.86, 0.12, 0.50)
	horiz_wind = horiz_wind.normalized()

	# Camada 1 — Cortina distante (fundo fino e fechado)
	_rain_far_proc = _ensure_rain_process_material(rain_particles)
	_rain_far_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	_rain_far_proc.emission_ring_axis = Vector3.UP
	_rain_far_proc.emission_ring_height = 2.0
	_rain_far_proc.emission_ring_radius = 28.0
	_rain_far_proc.emission_ring_inner_radius = 6.5
	_rain_far_proc.direction = wind_n
	_rain_far_proc.spread = 2.5
	_rain_far_proc.initial_velocity_min = 19.0
	_rain_far_proc.initial_velocity_max = 24.0
	_rain_far_proc.gravity = Vector3(0.0, -4.0, 0.0)
	_rain_far_mat = _ensure_rain_draw_material(rain_particles, Vector2(0.016, 0.92), false)
	_rain_far_mat.albedo_color = Color(0.50, 0.58, 0.63, 0.20)
	rain_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain_particles.visibility_aabb = AABB(Vector3(-34.0, -30.0, -34.0), Vector3(68.0, 36.0, 68.0))
	rain_particles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	rain_particles.amount = 900
	rain_particles.lifetime = 1.1
	rain_particles.preprocess = 0.5
	rain_particles.fixed_fps = 30
	rain_particles.emitting = false
	rain_particles.visible = false

	# Camada 2 — Gotas próximas (peso e velocidade, mesma inclinação de vento)
	_rain_near_proc = _ensure_rain_process_material(rain_near_particles)
	_rain_near_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	_rain_near_proc.emission_ring_axis = Vector3.UP
	_rain_near_proc.emission_ring_height = 1.6
	_rain_near_proc.emission_ring_radius = 9.5
	_rain_near_proc.emission_ring_inner_radius = rain_near_inner_radius_open
	_rain_near_proc.direction = wind_n
	_rain_near_proc.spread = 2.0
	_rain_near_proc.initial_velocity_min = 27.0
	_rain_near_proc.initial_velocity_max = 33.0
	_rain_near_proc.gravity = Vector3(0.0, -9.8, 0.0)
	_rain_near_mat = _ensure_rain_draw_material(rain_near_particles, Vector2(0.022, 0.46), false)
	_rain_near_mat.albedo_color = Color(0.56, 0.64, 0.70, 0.34)
	rain_near_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain_near_particles.visibility_aabb = AABB(Vector3(-14.0, -22.0, -14.0), Vector3(28.0, 26.0, 28.0))
	rain_near_particles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	rain_near_particles.amount = 460
	rain_near_particles.lifetime = 0.65
	rain_near_particles.preprocess = 0.35
	rain_near_particles.fixed_fps = 30
	rain_near_particles.emitting = false
	rain_near_particles.visible = false

	# Camada 3 — Spray / névoa baixa rente à água (~0.0–1.5 m)
	_rain_spray_proc = _ensure_rain_process_material(rain_spray_particles)
	_rain_spray_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	_rain_spray_proc.emission_ring_axis = Vector3.UP
	_rain_spray_proc.emission_ring_height = 0.85
	_rain_spray_proc.emission_ring_radius = 24.0
	_rain_spray_proc.emission_ring_inner_radius = rain_spray_inner_radius_open
	_rain_spray_proc.direction = horiz_wind
	_rain_spray_proc.spread = 28.0
	_rain_spray_proc.initial_velocity_min = 1.4
	_rain_spray_proc.initial_velocity_max = 3.2
	_rain_spray_proc.gravity = Vector3(0.0, -0.35, 0.0)
	_rain_spray_proc.scale_min = 0.8
	_rain_spray_proc.scale_max = 1.6
	_rain_spray_proc.color_ramp = _build_spray_fade_ramp()
	_rain_spray_mat = _ensure_rain_draw_material(rain_spray_particles, Vector2(2.6, 1.1), true)
	_rain_spray_mat.albedo_color = Color(0.36, 0.44, 0.49, 0.14)
	_rain_spray_mat.albedo_texture = _build_soft_spray_texture()
	rain_spray_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain_spray_particles.visibility_aabb = AABB(Vector3(-28.0, -3.0, -28.0), Vector3(56.0, 7.0, 56.0))
	rain_spray_particles.amount = 180
	rain_spray_particles.lifetime = 1.6
	rain_spray_particles.preprocess = 0.6
	rain_spray_particles.fixed_fps = 24
	rain_spray_particles.emitting = false
	rain_spray_particles.visible = false


func _ensure_rain_process_material(node: GPUParticles3D) -> ParticleProcessMaterial:
	var proc: ParticleProcessMaterial = null
	if node.process_material is ParticleProcessMaterial:
		proc = (node.process_material as ParticleProcessMaterial).duplicate() as ParticleProcessMaterial
	else:
		proc = ParticleProcessMaterial.new()
	node.process_material = proc
	return proc


func _ensure_rain_draw_material(node: GPUParticles3D, quad_size: Vector2, is_spray: bool) -> StandardMaterial3D:
	var quad: QuadMesh = null
	if node.draw_pass_1 is QuadMesh:
		quad = (node.draw_pass_1 as QuadMesh).duplicate() as QuadMesh
	else:
		quad = QuadMesh.new()
	quad.size = quad_size
	var mat: StandardMaterial3D = null
	if quad.material is StandardMaterial3D:
		mat = (quad.material as StandardMaterial3D).duplicate() as StandardMaterial3D
	else:
		mat = StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if is_spray:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.vertex_color_use_as_albedo = true
		mat.particles_anim_h_frames = 1
		mat.particles_anim_v_frames = 1
		mat.particles_anim_loop = false
	else:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = mat
	node.draw_pass_1 = quad
	return mat


func _build_soft_spray_texture() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.85),
		Color(1.0, 1.0, 1.0, 0.28),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.gradient = grad
	return tex


func _build_spray_fade_ramp() -> GradientTexture1D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.22, 0.72, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.82),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.width = 32
	ramp.gradient = grad
	return ramp


func _sync_rain_layers_visuals() -> void:
	var rain_strength: float = clampf(float(_current_surface.get("rain_strength", 0.0)), 0.0, 1.0)
	var should_emit: bool = (not _last_rain_submerged) and rain_strength > 0.03
	var ratio: float = clampf(rain_strength, 0.05, 1.0)

	var night_blend: float = 0.0
	if night_rain_override or current_weather == WeatherState.NIGHT:
		night_blend = 1.0
	else:
		night_blend = clampf(1.0 - smoothstep(-0.18, 0.06, _sun_direction.y), 0.0, 1.0)
	night_blend = maxf(night_blend, clampf(_solar_eclipse_weight * 0.85, 0.0, 1.0))

	if _rain_far_mat != null:
		_rain_far_mat.albedo_color = Color(0.50, 0.58, 0.63, 0.20).lerp(
			Color(0.24, 0.30, 0.35, 0.14),
			night_blend
		)
	if _rain_near_mat != null:
		_rain_near_mat.albedo_color = Color(0.56, 0.64, 0.70, 0.34).lerp(
			Color(0.30, 0.36, 0.42, 0.22),
			night_blend
		)
	if _rain_spray_mat != null:
		_rain_spray_mat.albedo_color = Color(0.36, 0.44, 0.49, 0.14).lerp(
			Color(0.14, 0.19, 0.23, 0.09),
			night_blend
		)

	for layer: GPUParticles3D in get_rain_layer_nodes():
		layer.amount_ratio = ratio if should_emit else 0.0
		layer.emitting = should_emit
		layer.visible = should_emit


func _setup_runtime_resources() -> void:
	if world_env != null:
		if world_env.environment != null:
			_runtime_env = world_env.environment.duplicate() as Environment
		else:
			_runtime_env = Environment.new()

		_runtime_env.background_mode = Environment.BG_SKY
		_runtime_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		_runtime_env.ambient_light_sky_contribution = _surface_sky_contribution
		_runtime_env.tonemap_mode = Environment.TONE_MAPPER_AGX
		_runtime_env.tonemap_exposure = 1.0
		_runtime_env.fog_enabled = true
		_runtime_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		_runtime_env.fog_height = _surface_fog_height
		_runtime_env.fog_height_density = _surface_fog_height_density
		_runtime_env.adjustment_enabled = true
		_runtime_env.adjustment_brightness = _brightness
		_runtime_env.adjustment_contrast = DEFAULT_ADJUSTMENT_CONTRAST
		_runtime_env.adjustment_saturation = DEFAULT_ADJUSTMENT_SATURATION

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
	_setup_rain_layers()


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
		combined["sky_top_color"] = Color(0.012, 0.018, 0.028, 1.0)
		combined["sky_horizon_color"] = Color(0.036, 0.052, 0.068, 1.0)
		combined["cloud_color_lit"] = Color(0.075, 0.098, 0.122, 1.0)
		combined["cloud_color_shadow"] = Color(0.022, 0.030, 0.042, 1.0)
		combined["cloud_coverage"] = rain_p["cloud_coverage"]
		combined["cloud_density"] = rain_p["cloud_density"]
		combined["cloud_speed"] = rain_p["cloud_speed"]
		combined["celestial_intensity"] = 0.05
		combined["star_intensity"] = 0.0
		combined["sun_energy"] = 0.15
		combined["ambient_energy"] = 0.17
		combined["fog_color"] = Color(0.032, 0.048, 0.064, 1.0)
		combined["fog_density"] = 0.027
		combined["fog_sky_affect"] = 0.88
		combined["fog_height"] = 3.8
		combined["fog_height_density"] = 0.28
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
	_update_surface_atmosphere_state(solar)

	var rain_w: float = float(solar["rain_weight"])
	var sky_top_col: Color = _current_surface["sky_top_color"] as Color
	var sky_horizon_col: Color = _current_surface["sky_horizon_color"] as Color
	var star_int: float = float(_current_surface["star_intensity"])

	var is_night_preset: bool = (current_weather == WeatherState.NIGHT) or night_rain_override
	var data: WeatherCycleData = _get_effective_cycle_data()
	var ew: float = clampf(_solar_eclipse_weight, 0.0, 1.0)
	var bw: float = clampf(_blood_moon_weight, 0.0, 1.0)
	if not is_night_preset:
		if rain_w > 0.0:
			var rain_sunset_w: float = clampf(float(solar["raw_sunset"]) * float(solar["twilight_sat_keep"]), 0.0, 1.0)
			if rain_sunset_w > 0.0:
				var dirty_mauve := Color(0.145, 0.112, 0.138, 1.0)
				sky_horizon_col = sky_horizon_col.lerp(dirty_mauve, rain_sunset_w * 0.65 * rain_w)
		else:
			var continuous_night_t: float = 1.0 - smoothstep(-0.20, -0.06, _sun_direction.y)
			if continuous_night_t > 0.0:
				sky_top_col = sky_top_col.lerp(Color(0.018, 0.032, 0.058, 1.0), continuous_night_t)
				sky_horizon_col = sky_horizon_col.lerp(Color(0.055, 0.085, 0.125, 1.0), continuous_night_t)
			var auto_stars: float = (1.0 - smoothstep(-0.22, -0.12, _sun_direction.y)) * 0.48
			star_int = maxf(star_int, auto_stars)

	if ew > 0.001:
		sky_top_col = sky_top_col.lerp(data.solar_eclipse_sky_top_color, ew * 0.92)
		sky_horizon_col = sky_horizon_col.lerp(data.solar_eclipse_horizon_color, ew * 0.92)
		star_int = maxf(star_int, ew * 0.36 * (1.0 - rain_w))
	if bw > 0.001:
		sky_top_col = sky_top_col.lerp(data.blood_moon_sky_top_color, bw * 0.85)
		sky_horizon_col = sky_horizon_col.lerp(data.blood_moon_horizon_color, bw * 0.85)

	if sun_light != null:
		_apply_solar_light_orientation()
		var base_light_col: Color = _current_surface["sun_color"] as Color
		var allow_solar_tint: bool = (current_weather == WeatherState.DAY) and not night_rain_override
		var day_light_blend: float = (
			smoothstep(-0.08, 0.02, _sun_direction.y) * (1.0 - rain_w)
			if allow_solar_tint
			else 0.0
		)
		var light_col: Color = base_light_col.lerp(solar["core_color"] as Color, day_light_blend)
		if ew > 0.001:
			light_col = light_col.lerp(Color(0.68, 0.78, 0.92, 1.0), ew * 0.90)
		if bw > 0.001:
			light_col = light_col.lerp(data.blood_moon_color, bw * 0.88)
		sun_light.light_color = light_col

	if _runtime_sky_mat != null:
		_runtime_sky_mat.set_shader_parameter(&"sky_top_color", sky_top_col)
		_runtime_sky_mat.set_shader_parameter(&"sky_horizon_color", sky_horizon_col)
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
		_runtime_sky_mat.set_shader_parameter(&"star_intensity", star_int)
		_runtime_sky_mat.set_shader_parameter(&"horizon_haze_height", float(_current_surface["horizon_haze_height"]))
		_apply_solar_uniforms(solar)

	_sync_rain_layers_visuals()
	_sync_ocean_celestial_lighting()


func _sample_solar_palette() -> Dictionary:
	var data: WeatherCycleData = _get_effective_cycle_data()
	var y: float = _sun_direction.y
	# Clamp de crepúsculo: corta saturação primeiro (0.0 -> -0.10), energia depois (0.0 -> -0.18).
	var twilight_sat_keep: float = smoothstep(-0.10, 0.0, y)
	var twilight_desat: float = 1.0 - twilight_sat_keep
	var below_horizon_decay: float = smoothstep(-0.18, 0.0, y)
	var post_sunset_cap: float = lerpf(0.55, 1.0, smoothstep(-0.04, 0.0, y))

	var is_rain_mode: bool = (current_weather == WeatherState.RAIN) or night_rain_override
	var rain_weight: float = 1.0 if is_rain_mode else 0.0
	var horizon_energy: float = clampf(below_horizon_decay * post_sunset_cap * lerpf(1.0, 0.55, rain_weight), 0.0, 2.0)

	var raw_sunset: float = clampf(
		data.sample_curve_safe(data.sunset_weight_curve, clampf(y, 0.0, 1.0), 0.0),
		0.0,
		1.0
	)
	var eff_sunset_weight: float = clampf(raw_sunset * below_horizon_decay * lerpf(1.0, 0.35, rain_weight), 0.0, 1.0)

	var core_col: Color = data.sample_gradient_safe(
		data.core_color_gradient, _time_of_day, Color(0.89, 0.93, 0.98, 1.0)
	)
	var horizon_col: Color = data.sample_gradient_safe(
		data.horizon_tint_gradient, _time_of_day, Color(0.40, 0.50, 0.59, 1.0)
	)
	var upper_lift_col: Color = data.sample_gradient_safe(
		data.upper_lift_color_gradient, _time_of_day, Color(0.94, 0.97, 1.0, 1.0)
	)
	var cloud_min_col: Color = data.sample_gradient_safe(
		data.cloud_tint_min_gradient, _time_of_day, Color(0.51, 0.60, 0.69, 1.0)
	)
	var cloud_max_col: Color = data.sample_gradient_safe(
		data.cloud_tint_max_gradient, _time_of_day, Color(0.79, 0.85, 0.90, 1.0)
	)

	if twilight_desat > 0.0:
		horizon_col = _desaturate_twilight(horizon_col, twilight_desat)
		core_col = _desaturate_twilight(core_col, twilight_desat)
		upper_lift_col = _desaturate_twilight(upper_lift_col, twilight_desat)
		cloud_min_col = _desaturate_twilight(cloud_min_col, twilight_desat)
		cloud_max_col = _desaturate_twilight(cloud_max_col, twilight_desat)

	if rain_weight > 0.0:
		var desat_t: float = 0.68 * rain_weight
		var rain_sunset_mix: float = clampf(raw_sunset * twilight_sat_keep, 0.0, 1.0)
		var rain_target_horizon: Color = Color(0.095, 0.138, 0.152, 1.0).lerp(
			Color(0.145, 0.112, 0.138, 1.0),
			rain_sunset_mix * 0.72
		)
		horizon_col = _desaturate_cool_rain(horizon_col, desat_t).lerp(rain_target_horizon, 0.55 * rain_weight)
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
		"horizon_energy": horizon_energy,
		"twilight_sat_keep": twilight_sat_keep,
		"raw_sunset": raw_sunset,
	}


func _update_surface_atmosphere_state(solar: Dictionary) -> void:
	var data: WeatherCycleData = _get_effective_cycle_data()
	var flip_attenuation: float = smoothstep(0.0, 0.045, absf(_sun_direction.y))
	var curve_amb: float = data.sample_curve_safe(data.ambient_energy_curve, _time_of_day, 0.68)
	var curve_fog_e: float = data.sample_curve_safe(data.fog_energy_curve, _time_of_day, 1.0)
	var curve_sun_e: float = data.sample_curve_safe(data.sun_energy_curve, _time_of_day, 1.0)
	var curve_sky_c: float = data.sample_curve_safe(data.sky_contribution_curve, _time_of_day, 0.0)

	var rain_w: float = float(solar["rain_weight"])
	var is_night_preset: bool = (current_weather == WeatherState.NIGHT) or night_rain_override

	# Estado óptico efetivo para a superfície do oceano (pronto para overrides da Etapa 5).
	var y: float = _sun_direction.y
	var core_col: Color = solar["core_color"] as Color
	var horizon_col: Color = solar["horizon_tint"] as Color
	var sunset_w: float = float(solar["sunset_weight"])
	var h_energy: float = clampf(float(solar["horizon_energy"]), 0.0, 1.0)
	_surface_horizon_energy = float(solar["horizon_energy"])
	_surface_rain_weight = rain_w

	var surf_sol_col: Color = core_col.lerp(horizon_col, sunset_w * 0.35 * (1.0 - rain_w))
	if rain_w > 0.0:
		surf_sol_col = _desaturate_cool_rain(surf_sol_col, 0.65 * rain_w)
	_surface_solar_color = surf_sol_col

	var horizon_scale: float = lerpf(0.25, 1.0, h_energy) if y < 0.0 else 1.0
	_surface_solar_horizon_color = Color(
		horizon_col.r * horizon_scale,
		horizon_col.g * horizon_scale,
		horizon_col.b * horizon_scale,
		1.0
	)

	var day_solar_gate: float = smoothstep(0.0, 0.045, y)
	var solar_elev_scale: float = lerpf(0.68, 1.0, smoothstep(0.04, 0.45, y))
	var rain_solar_atten: float = lerpf(1.0, 0.22, rain_w)
	if is_night_preset:
		_surface_solar_intensity = 0.0
	else:
		_surface_solar_intensity = clampf(day_solar_gate * solar_elev_scale * rain_solar_atten, 0.0, 2.0)

	_surface_moon_color = Color(0.58, 0.72, 0.92, 1.0)
	var moon_elev: float = maxf(_moon_direction.y, 0.0)
	var night_gate: float = smoothstep(0.02, 0.14, maxf(-y, 0.0))
	var moon_above_gate: float = smoothstep(0.0, 0.12, moon_elev)
	var moon_rain_atten: float = lerpf(1.0, 0.18, rain_w)
	_surface_moon_intensity = clampf(0.38 * night_gate * moon_above_gate * moon_rain_atten, 0.0, 2.0)

	var moon_light_fade: float = lerpf(0.04, 1.0, smoothstep(0.0, 0.06, _moon_direction.y))
	var base_sun_e: float = float(_current_surface.get("sun_energy", 1.05))
	var base_amb_e: float = float(_current_surface.get("ambient_energy", 0.72))
	var base_fog_h: float = float(_current_surface.get("fog_height", 1.2))
	var base_fog_hd: float = float(_current_surface.get("fog_height_density", 0.08))
	var base_fog_dens: float = float(_current_surface.get("fog_density", 0.0085))
	var base_fog_sky: float = float(_current_surface.get("fog_sky_affect", 0.55))
	var base_fog_col: Color = _current_surface.get("fog_color", Color(0.42, 0.50, 0.55, 1.0)) as Color
	var base_amb_col: Color = _current_surface.get("ambient_color", Color(0.34, 0.42, 0.48, 1.0)) as Color

	if is_night_preset:
		_surface_light_energy = base_sun_e * flip_attenuation * moon_light_fade
		_surface_ambient_energy = base_amb_e
		_surface_sky_contribution = 0.0
		_surface_ambient_color = base_amb_col
		_surface_fog_color = base_fog_col
		_surface_fog_density = base_fog_dens
		_surface_fog_sky_affect = base_fog_sky
		_surface_fog_height = base_fog_h
		_surface_fog_height_density = base_fog_hd
	else:
		# Dia / Chuva diurna:
		if _sun_direction.y >= 0.0:
			_surface_light_energy = base_sun_e * curve_sun_e * flip_attenuation
		else:
			var moon_target_e: float = lerpf(0.26, 0.15, rain_w) * moon_light_fade
			_surface_light_energy = lerpf(base_sun_e * curve_sun_e, moon_target_e, smoothstep(0.0, -0.10, _sun_direction.y)) * flip_attenuation

		if rain_w > 0.0:
			_surface_ambient_energy = minf(base_amb_e, curve_amb * 0.58)
			_surface_sky_contribution = curve_sky_c * 0.25
			_surface_ambient_color = base_amb_col
			var rain_sunset_mix: float = clampf(float(solar["raw_sunset"]) * float(solar["twilight_sat_keep"]), 0.0, 1.0)
			var dirty_mauve := Color(0.145, 0.112, 0.138, 1.0)
			_surface_fog_color = base_fog_col.lerp(dirty_mauve, rain_sunset_mix * 0.65 * rain_w)
			_surface_fog_density = base_fog_dens
			_surface_fog_sky_affect = base_fog_sky
			_surface_fog_height = base_fog_h
			_surface_fog_height_density = base_fog_hd
		else:
			_surface_ambient_energy = curve_amb
			_surface_sky_contribution = curve_sky_c
			var night_cool_t: float = 1.0 - smoothstep(-0.18, 0.18, _sun_direction.y)
			_surface_ambient_color = base_amb_col.lerp(Color(0.075, 0.105, 0.165, 1.0), night_cool_t)

			var fog_scale: float = lerpf(0.45, 1.0, curve_fog_e)
			var scaled_fog := Color(base_fog_col.r * fog_scale, base_fog_col.g * fog_scale, base_fog_col.b * fog_scale, 1.0)
			var twilight_slate := Color(0.105, 0.095, 0.125, 1.0)
			var dusk_mauve_t: float = clampf(float(solar["sunset_weight"]) * float(solar["twilight_sat_keep"]) * 0.45, 0.0, 1.0)
			var cooled_fog: Color = scaled_fog.lerp(twilight_slate, dusk_mauve_t)
			_surface_fog_color = cooled_fog.lerp(Color(0.045, 0.070, 0.105, 1.0), smoothstep(0.0, -0.18, _sun_direction.y))

			var penumbra_boost: float = clampf(
				float(solar["sunset_weight"]) * (1.0 - rain_w) + (1.0 - smoothstep(-0.18, 0.05, _sun_direction.y)) * 0.45,
				0.0,
				1.0
			)
			_surface_fog_height = lerpf(base_fog_h, 2.3, penumbra_boost)
			_surface_fog_height_density = lerpf(base_fog_hd, 0.18, penumbra_boost)
			_surface_fog_density = lerpf(base_fog_dens, 0.0135, clampf(penumbra_boost * 0.75, 0.0, 1.0))
			_surface_fog_sky_affect = lerpf(base_fog_sky, 0.72, clampf(penumbra_boost * 0.6, 0.0, 1.0))

	# Calibração temporária de penumbra em runtime (painel debug), propagada via get_surface_*.
	var dbg_pen: float = clampf(debug_penumbra_darkness, 0.25, 2.0)
	if not is_equal_approx(dbg_pen, 1.0):
		var penumbra_window: float = clampf(
			maxf(
				float(solar["raw_sunset"]) * smoothstep(-0.32, -0.05, y),
				smoothstep(-0.38, -0.22, y) * (1.0 - smoothstep(0.08, 0.35, y))
			),
			0.0,
			1.0
		)
		if penumbra_window > 0.001:
			var eff_scale: float = lerpf(1.0, 1.0 / dbg_pen, penumbra_window)
			_surface_ambient_energy = clampf(_surface_ambient_energy * eff_scale, 0.02, 1.5)
			_surface_sky_contribution = clampf(_surface_sky_contribution * eff_scale, 0.0, 1.0)

	# Etapa 5: Overrides sóbrios de Eclipse Solar Total e Lua de Sangue sobre getters/água.
	var ew: float = clampf(_solar_eclipse_weight, 0.0, 1.0)
	if ew > 0.001:
		_surface_light_energy *= lerpf(1.0, data.solar_eclipse_sun_energy_scale, ew)
		_surface_ambient_energy *= lerpf(1.0, data.solar_eclipse_ambient_scale, ew)
		_surface_sky_contribution *= lerpf(1.0, data.solar_eclipse_sky_contribution_scale, ew)
		_surface_ambient_color = _surface_ambient_color.lerp(Color(0.05, 0.068, 0.095, 1.0), ew * 0.85)
		_surface_fog_color = _surface_fog_color.lerp(data.solar_eclipse_fog_color, ew * 0.90)
		_surface_fog_density = maxf(_surface_fog_density, lerpf(_surface_fog_density, 0.016, ew))
		_surface_fog_height_density += data.solar_eclipse_fog_height_density_boost * ew
		_surface_solar_color = _surface_solar_color.lerp(data.solar_eclipse_corona_color, ew)
		_surface_solar_horizon_color = _surface_solar_horizon_color.lerp(data.solar_eclipse_horizon_color, ew)
		_surface_solar_intensity *= lerpf(1.0, data.solar_eclipse_sun_energy_scale, ew)

	var bw: float = clampf(_blood_moon_weight, 0.0, 1.0)
	if bw > 0.001:
		_surface_light_energy *= lerpf(1.0, data.blood_moon_light_energy_scale, bw)
		_surface_ambient_color = _surface_ambient_color.lerp(data.blood_moon_ambient_color, bw * 0.85)
		_surface_fog_color = _surface_fog_color.lerp(data.blood_moon_fog_color, bw * 0.90)
		_surface_fog_height_density += 0.06 * bw
		_surface_moon_color = _surface_moon_color.lerp(data.blood_moon_color, bw)
		_surface_moon_intensity *= lerpf(1.0, data.blood_moon_light_energy_scale, bw)


func _apply_solar_uniforms(solar: Dictionary) -> void:
	if _runtime_sky_mat == null:
		return
	_runtime_sky_mat.set_shader_parameter(&"sun_dir", solar["sun_dir"] as Vector3)
	_runtime_sky_mat.set_shader_parameter(&"moon_dir", _moon_direction)
	_runtime_sky_mat.set_shader_parameter(&"core_color", solar["core_color"] as Color)
	_runtime_sky_mat.set_shader_parameter(&"horizon_tint", solar["horizon_tint"] as Color)
	_runtime_sky_mat.set_shader_parameter(&"upper_lift_color", solar["upper_lift_color"] as Color)
	_runtime_sky_mat.set_shader_parameter(&"cloud_tint_min", solar["cloud_tint_min"] as Color)
	_runtime_sky_mat.set_shader_parameter(&"cloud_tint_max", solar["cloud_tint_max"] as Color)
	var data: WeatherCycleData = _get_effective_cycle_data()
	_runtime_sky_mat.set_shader_parameter(&"sunset_weight", float(solar["sunset_weight"]))
	_runtime_sky_mat.set_shader_parameter(&"rain_weight", float(solar["rain_weight"]))
	_runtime_sky_mat.set_shader_parameter(&"horizon_energy", float(solar["horizon_energy"]))
	_runtime_sky_mat.set_shader_parameter(&"solar_eclipse_weight", _solar_eclipse_weight)
	_runtime_sky_mat.set_shader_parameter(&"blood_moon_weight", _blood_moon_weight)
	_runtime_sky_mat.set_shader_parameter(&"solar_eclipse_corona_color", data.solar_eclipse_corona_color)
	_runtime_sky_mat.set_shader_parameter(&"blood_moon_color", data.blood_moon_color)
	_runtime_sky_mat.set_shader_parameter(&"blood_moon_halo_color", data.blood_moon_halo_color)


func _sync_ocean_celestial_lighting() -> void:
	if (_ocean == null or not is_instance_valid(_ocean)) and is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			_ocean = tree.get_first_node_in_group(&"ocean") as Ocean
	if _ocean != null and is_instance_valid(_ocean) and _ocean.has_method(&"sync_celestial_surface_lighting"):
		_ocean.sync_celestial_surface_lighting(
			_sun_direction,
			_surface_solar_color,
			_surface_solar_horizon_color,
			_surface_solar_intensity,
			_surface_moon_color,
			_surface_moon_intensity,
			_surface_rain_weight,
			_moon_direction
		)


func _desaturate_twilight(col: Color, amount: float) -> Color:
	var lum: float = col.r * 0.2126 + col.g * 0.7152 + col.b * 0.0722
	var muted_slate := Color(lum * 0.84, lum * 0.86, lum * 1.04, col.a)
	return col.lerp(muted_slate, clampf(amount, 0.0, 1.0))


func _desaturate_cool_rain(col: Color, amount: float) -> Color:
	var lum: float = col.r * 0.2126 + col.g * 0.7152 + col.b * 0.0722
	var cool_gray := Color(lum * 0.90, lum * 0.98, lum * 1.06, col.a)
	return col.lerp(cool_gray, clampf(amount, 0.0, 1.0))


func _apply_environment_surface_fallback() -> void:
	if _runtime_env != null:
		_runtime_env.background_color = _surface_fog_color
		_runtime_env.fog_light_color = _surface_fog_color
		_runtime_env.fog_density = _surface_fog_density
		_runtime_env.fog_sky_affect = _surface_fog_sky_affect
		_runtime_env.fog_height = _surface_fog_height
		_runtime_env.fog_height_density = _surface_fog_height_density
		_runtime_env.ambient_light_color = _surface_ambient_color
		_runtime_env.ambient_light_energy = _surface_ambient_energy
		_runtime_env.ambient_light_sky_contribution = _surface_sky_contribution
	if sun_light != null:
		sun_light.light_energy = _surface_light_energy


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
	_moon_direction = _compute_moon_direction()


func _initialize_rare_events() -> void:
	var data: WeatherCycleData = _get_effective_cycle_data()
	_days_since_last_solar_eclipse = maxi(data.initial_days_since_solar_eclipse, 0)
	_days_since_last_blood_moon = maxi(data.initial_days_since_blood_moon, 0)
	if persist_rare_event_timers and not _is_headless_runtime():
		load_rare_event_state()
	# Nunca sortear aleatoriamente em _ready(): marca a janela inicial como já avaliada.
	if is_daytime():
		_last_rolled_solar_day_id = _day_count
	else:
		_last_rolled_blood_night_id = _get_current_night_id()
	_moon_direction = _compute_moon_direction()
	_update_rare_event_weights()


func _get_current_night_id() -> int:
	if _time_of_day >= 0.75:
		return _day_count
	if _time_of_day < 0.25:
		return _day_count - 1
	return INVALID_NIGHT_ID


func _on_day_incremented() -> void:
	_day_count += 1
	_days_since_last_solar_eclipse += 1
	_days_since_last_blood_moon += 1
	day_passed.emit(_day_count)


func _evaluate_rare_event_rolls() -> void:
	if _forced_rare_event != RareEventType.NONE:
		return
	var data: WeatherCycleData = _get_effective_cycle_data()
	if is_daytime():
		var day_id: int = _day_count
		if _last_rolled_solar_day_id != day_id:
			_last_rolled_solar_day_id = day_id
			if is_solar_eclipse_eligible() and day_id != _blocked_solar_day_id and _scheduled_blood_moon_night_id != (day_id - 1):
				if _rare_rng.randf() < clampf(data.solar_eclipse_daily_chance, 0.0, 1.0):
					_scheduled_solar_eclipse_day_id = day_id
					_blocked_blood_night_id = day_id
	else:
		var night_id: int = _get_current_night_id()
		if night_id != INVALID_NIGHT_ID and _last_rolled_blood_night_id != night_id:
			_last_rolled_blood_night_id = night_id
			if is_blood_moon_eligible() and night_id != _blocked_blood_night_id and _scheduled_solar_eclipse_day_id != night_id:
				if _rare_rng.randf() < clampf(data.blood_moon_daily_chance, 0.0, 1.0):
					_scheduled_blood_moon_night_id = night_id
					_days_since_last_blood_moon = 0
					_last_rare_event_cycle_id = night_id
					_blocked_solar_day_id = night_id + 1
					_auto_save_rare_event_state()


func _update_rare_event_weights() -> void:
	var data: WeatherCycleData = _get_effective_cycle_data()
	if _scheduled_solar_eclipse_day_id != -1 and (_day_count != _scheduled_solar_eclipse_day_id or not is_daytime()):
		_scheduled_solar_eclipse_day_id = -1
	if _scheduled_blood_moon_night_id != INVALID_NIGHT_ID and is_daytime():
		_scheduled_blood_moon_night_id = INVALID_NIGHT_ID

	var sep_deg: float = get_sun_moon_separation_degrees()
	var eclipse_allowed: bool = (
		_forced_rare_event == RareEventType.SOLAR_ECLIPSE
		or (_scheduled_solar_eclipse_day_id == _day_count and is_daytime())
	)
	var eclipse_w: float = 0.0
	if eclipse_allowed and _sun_direction.y > 0.0:
		var overlap_start: float = maxf(data.moon_eclipse_overlap_start_degrees, 1.0)
		var totality_deg: float = clampf(data.moon_eclipse_totality_degrees, 0.1, overlap_start - 0.1)
		if sep_deg <= overlap_start:
			var overlap_w: float = 1.0 - smoothstep(totality_deg, overlap_start, sep_deg)
			eclipse_w = overlap_w * smoothstep(0.0, 0.04, _sun_direction.y)

	if (
		eclipse_w > 0.001
		and _forced_rare_event != RareEventType.SOLAR_ECLIPSE
		and _scheduled_solar_eclipse_day_id == _day_count
		and _consumed_solar_eclipse_day_id != _day_count
	):
		_consumed_solar_eclipse_day_id = _day_count
		_days_since_last_solar_eclipse = 0
		_last_rare_event_cycle_id = _day_count
		_blocked_blood_night_id = _day_count
		_auto_save_rare_event_state()

	var blood_w: float = 0.0
	var night_id: int = _get_current_night_id()
	if _forced_rare_event == RareEventType.BLOOD_MOON or (_scheduled_blood_moon_night_id != INVALID_NIGHT_ID and _scheduled_blood_moon_night_id == night_id):
		blood_w = (1.0 - smoothstep(-0.08, 0.0, _sun_direction.y)) * smoothstep(0.0, 0.08, _moon_direction.y)

	_solar_eclipse_weight = clampf(eclipse_w, 0.0, 1.0)
	_blood_moon_weight = clampf(blood_w, 0.0, 1.0)

	var new_active: int = RareEventType.NONE
	if _solar_eclipse_weight > 0.001:
		new_active = RareEventType.SOLAR_ECLIPSE
	elif _blood_moon_weight > 0.001:
		new_active = RareEventType.BLOOD_MOON

	if new_active != _active_rare_event:
		var prev_active: int = _active_rare_event
		_active_rare_event = new_active
		if prev_active != RareEventType.NONE:
			rare_event_ended.emit(prev_active, _day_count)
		if new_active != RareEventType.NONE:
			rare_event_started.emit(new_active, _day_count)


func _clear_solar_eclipse_only() -> void:
	if _forced_rare_event == RareEventType.SOLAR_ECLIPSE:
		_forced_rare_event = RareEventType.NONE
	_scheduled_solar_eclipse_day_id = -1


func _clear_blood_moon_only() -> void:
	if _forced_rare_event == RareEventType.BLOOD_MOON:
		_forced_rare_event = RareEventType.NONE
	_scheduled_blood_moon_night_id = INVALID_NIGHT_ID


func _auto_save_rare_event_state() -> void:
	if _suppress_rare_event_autosave:
		return
	if persist_rare_event_timers and not _is_headless_runtime():
		save_rare_event_state()


func _is_headless_runtime() -> bool:
	return DisplayServer.get_name().to_lower().contains("headless")


func _advance_solar_clock(delta: float) -> void:
	var duration: float = _get_effective_cycle_data().get_effective_duration()
	var effective_delta: float = delta * maxf(debug_time_scale, 0.0)
	var raw_time: float = _time_of_day + (effective_delta / duration)
	if raw_time >= 1.0:
		var wrapped_days: int = int(floor(raw_time))
		_time_of_day = WeatherCycleData.normalize_time(raw_time)
		for _i: int in range(wrapped_days):
			_on_day_incremented()
		if wrapped_days > 0:
			_auto_save_rare_event_state()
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


func _compute_moon_orbit_basis() -> Dictionary:
	var data: WeatherCycleData = _get_effective_cycle_data()
	var raw_cross: float = data.solar_eclipse_center_time if data.moon_crossing_time_of_day < 0.0 else data.moon_crossing_time_of_day
	var crossing_time: float = WeatherCycleData.normalize_time(raw_cross)
	var crossing_dir: Vector3 = _compute_sun_direction(crossing_time)
	var sun_next: Vector3 = _compute_sun_direction(WeatherCycleData.normalize_time(crossing_time + 0.15))
	var sun_plane_normal: Vector3 = crossing_dir.cross(sun_next)
	if sun_plane_normal.length_squared() < 0.000001:
		sun_plane_normal = Vector3.BACK
	sun_plane_normal = sun_plane_normal.normalized()
	var moon_plane_normal: Vector3 = (Basis(crossing_dir, deg_to_rad(data.moon_orbit_plane_angle_degrees)) * sun_plane_normal).normalized()
	var moon_tangent: Vector3 = moon_plane_normal.cross(crossing_dir)
	if moon_tangent.length_squared() < 0.000001:
		var fallback_ref: Vector3 = Vector3.RIGHT if absf(crossing_dir.dot(Vector3.RIGHT)) < 0.9 else Vector3.UP
		moon_tangent = crossing_dir.cross(fallback_ref)
	moon_tangent = moon_tangent.normalized()
	return {
		"crossing_time": crossing_time,
		"crossing_dir": crossing_dir,
		"sun_plane_normal": sun_plane_normal,
		"moon_plane_normal": moon_plane_normal,
		"moon_tangent": moon_tangent,
	}


func _compute_moon_direction() -> Vector3:
	var data: WeatherCycleData = _get_effective_cycle_data()
	if _forced_rare_event == RareEventType.SOLAR_ECLIPSE and _sun_direction.y > 0.0:
		return _sun_direction

	var basis: Dictionary = _compute_moon_orbit_basis()
	var crossing_t: float = float(basis["crossing_time"])
	var crossing_dir: Vector3 = basis["crossing_dir"] as Vector3
	var moon_tangent: Vector3 = basis["moon_tangent"] as Vector3

	if _scheduled_solar_eclipse_day_id == _day_count and is_daytime():
		var theta_eclipse: float = (_time_of_day - crossing_t) * TAU * data.moon_orbit_speed_ratio
		var rise_end: float = minf(crossing_t - 0.14, 0.36)
		if rise_end > 0.255 and _time_of_day < rise_end:
			theta_eclipse = lerpf(-2.05, theta_eclipse, smoothstep(0.25, rise_end, _time_of_day))
		return (crossing_dir * cos(theta_eclipse) + moon_tangent * sin(theta_eclipse)).normalized()

	var t_opp: float = WeatherCycleData.normalize_time(crossing_t + 0.5)
	var drift_angle: float = (float(_day_count) + _time_of_day) * (1.0 - data.moon_orbit_speed_ratio) * TAU
	var phase_offset: float = 0.35 + 0.15 * sin(drift_angle)
	var theta_normal: float = (_time_of_day - t_opp) * TAU + phase_offset
	var candidate: Vector3 = (crossing_dir * cos(theta_normal) + moon_tangent * sin(theta_normal)).normalized()

	if _forced_rare_event == RareEventType.BLOOD_MOON and _sun_direction.y < 0.0 and candidate.y < 0.30:
		var vis_theta: float = 0.35
		candidate = (crossing_dir * cos(vis_theta) + moon_tangent * sin(vis_theta)).normalized()

	var min_sep: float = clampf(data.moon_min_normal_separation_degrees, 10.0, 150.0)
	var sep_deg: float = rad_to_deg(acos(clampf(_sun_direction.dot(candidate), -1.0, 1.0)))
	if sep_deg < min_sep:
		var opp_theta: float = theta_normal + PI
		var cand_opp: Vector3 = (crossing_dir * cos(opp_theta) + moon_tangent * sin(opp_theta)).normalized()
		var opp_sep: float = rad_to_deg(acos(clampf(_sun_direction.dot(cand_opp), -1.0, 1.0)))
		if opp_sep > sep_deg:
			candidate = cand_opp
		else:
			var step_rad: float = deg_to_rad(10.0)
			for i: int in range(1, 19):
				for sign_dir: float in [1.0, -1.0]:
					var test_theta: float = theta_normal + sign_dir * float(i) * step_rad
					var test_dir: Vector3 = (crossing_dir * cos(test_theta) + moon_tangent * sin(test_theta)).normalized()
					if rad_to_deg(acos(clampf(_sun_direction.dot(test_dir), -1.0, 1.0))) >= min_sep:
						candidate = test_dir
						break
				if rad_to_deg(acos(clampf(_sun_direction.dot(candidate), -1.0, 1.0))) >= min_sep:
					break

	return candidate


func _apply_solar_light_orientation() -> void:
	if sun_light == null:
		return
	# A mesma DirectionalLight3D é compartilhada entre Sol (dia) e Lua (noite):
	# quando sun_dir.y < 0, orienta pela órbita real da Lua quando acima do horizonte.
	var celestial_dir: Vector3
	if _sun_direction.y >= 0.0:
		celestial_dir = _sun_direction
	elif _moon_direction.y > 0.0:
		celestial_dir = _moon_direction
	else:
		celestial_dir = -_sun_direction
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
				"fog_sky_affect": 0.48,
				"fog_height": 1.8,
				"fog_height_density": 0.14,
				"rain_strength": 0.0,
			}
		WeatherState.RAIN:
			return {
				"sky_top_color": Color(0.032, 0.042, 0.056, 1.0),
				"sky_horizon_color": Color(0.095, 0.138, 0.152, 1.0),
				"ground_bottom_color": Color(0.025, 0.042, 0.052, 1.0),
				"cloud_color_lit": Color(0.165, 0.205, 0.230, 1.0),
				"cloud_color_shadow": Color(0.048, 0.062, 0.078, 1.0),
				"cloud_coverage": 0.93,
				"cloud_density": 0.98,
				"cloud_softness": 0.09,
				"cloud_scale": 1.9,
				"cloud_speed": Vector2(0.032, 0.014),
				"celestial_color": Color(0.46, 0.54, 0.60, 1.0),
				"celestial_intensity": 0.07,
				"star_intensity": 0.0,
				"horizon_haze_height": 0.32,
				"sun_rotation_deg": Vector3(-52.0, -18.0, 0.0),
				"sun_color": Color(0.54, 0.64, 0.72, 1.0),
				"sun_energy": 0.36,
				"ambient_color": Color(0.095, 0.135, 0.158, 1.0),
				"ambient_energy": 0.28,
				"fog_color": Color(0.088, 0.128, 0.145, 1.0),
				"fog_density": 0.024,
				"fog_sky_affect": 0.86,
				"fog_height": 3.5,
				"fog_height_density": 0.26,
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
				"fog_height": 1.2,
				"fog_height_density": 0.08,
				"rain_strength": 0.0,
			}
