class_name FearSystem
extends Node
## Barra de medo invisível ao jogador (0–100%), com taxas de clima, profundidade, moral e alívio.

signal fear_changed(current_fear: float, net_rate_per_sec: float)

const MAX_FEAR: float = 100.0

@export_group("Climate Increase (% per minute)")
@export var climate_cloudy_per_min: float = 5.0
@export var climate_rain_day_per_min: float = 10.0
@export var climate_night_no_rain_per_min: float = 10.0
@export var climate_rain_night_per_min: float = 25.0

@export_group("Morale Hook")
@export var morale_fear_gain_multiplier: float = 1.0
@export var morale_fear_relief_multiplier: float = 1.0
@export var max_environmental_horror_rate_per_sec: float = 0.65

@export_group("Relief (% per second)")
@export var boat_deck_relief_per_sec: float = 1.6
@export var boat_cabin_relief_per_sec: float = 3.2
@export var inhabited_island_relief_per_sec: float = 2.6
@export var light_source_relief_per_sec: float = 1.4
@export var default_light_relief_radius: float = 5.0

var current_fear: float = 0.0
var last_climate_rate_per_sec: float = 0.0
var last_depth_rate_per_sec: float = 0.0
var last_env_horror_rate_per_sec: float = 0.0
var last_relief_rate_per_sec: float = 0.0
var last_net_rate_per_sec: float = 0.0
var last_climate_profile: StringName = &"cloudy"
var last_submerged_depth: float = 0.0
var last_relief_reasons: PackedStringArray = PackedStringArray()

var _morale_provider: Callable = Callable()


func set_morale_modifiers(gain_multiplier: float, relief_multiplier: float = 1.0) -> void:
	morale_fear_gain_multiplier = clampf(gain_multiplier, 0.0, 3.0)
	morale_fear_relief_multiplier = clampf(relief_multiplier, 0.0, 3.0)


func bind_morale_provider(provider: Callable) -> void:
	_morale_provider = provider


func compute_climate_rate_per_sec(profile: StringName) -> float:
	match profile:
		&"rain_night":
			return climate_rain_night_per_min / 60.0
		&"rain_day":
			return climate_rain_day_per_min / 60.0
		&"night_clear":
			return climate_night_no_rain_per_min / 60.0
		&"cloudy":
			return climate_cloudy_per_min / 60.0
		_:
			return 0.0


func compute_depth_rate_per_sec(submerged_depth_m: float, is_in_water: bool) -> float:
	if not is_in_water or submerged_depth_m <= 0.0:
		return 0.0
	if submerged_depth_m < 20.0:
		return 1.0 / 20.0
	if submerged_depth_m < 30.0:
		return 1.0 / 15.0
	if submerged_depth_m < 50.0:
		return 1.0 / 12.0
	if submerged_depth_m < 75.0:
		return 1.0 / 9.0
	return 1.0 / 5.0


func step_fear(delta: float, context: Dictionary) -> float:
	if delta <= 0.0:
		return current_fear

	var gain_mult: float = morale_fear_gain_multiplier
	var relief_mult: float = morale_fear_relief_multiplier
	if _morale_provider.is_valid():
		var morale_data: Variant = _morale_provider.call()
		if morale_data is Dictionary:
			var m_dict: Dictionary = morale_data as Dictionary
			gain_mult = clampf(float(m_dict.get("gain_multiplier", gain_mult)), 0.0, 3.0)
			relief_mult = clampf(float(m_dict.get("relief_multiplier", relief_mult)), 0.0, 3.0)

	var profile: StringName = StringName(str(context.get("climate_profile", "cloudy")))
	var is_in_water: bool = bool(context.get("is_in_water", false))
	var depth_m: float = maxf(float(context.get("submerged_depth", 0.0)), 0.0)
	var on_boat: bool = bool(context.get("on_boat", false))
	var in_cabin: bool = bool(context.get("in_cabin", false))
	var on_inhabited_island: bool = bool(context.get("on_inhabited_island", false))
	var near_light: bool = bool(context.get("near_light", false))

	var climate_rate: float = compute_climate_rate_per_sec(profile)
	var depth_rate: float = compute_depth_rate_per_sec(depth_m, is_in_water)
	var env_bonus: float = clampf(float(context.get("env_horror_rate_bonus", 0.0)), 0.0, max_environmental_horror_rate_per_sec)
	var raw_gain: float = (climate_rate + depth_rate + env_bonus) * gain_mult

	var relief_rate: float = 0.0
	var reasons := PackedStringArray()
	if in_cabin:
		relief_rate += boat_cabin_relief_per_sec
		reasons.append("cabine")
	elif on_boat:
		relief_rate += boat_deck_relief_per_sec
		reasons.append("barco")

	if on_inhabited_island:
		relief_rate += inhabited_island_relief_per_sec
		reasons.append("ilha_habitada")

	if near_light:
		relief_rate += light_source_relief_per_sec
		reasons.append("luz")

	relief_rate *= relief_mult

	var net_rate: float = raw_gain - relief_rate
	var next_fear: float = clampf(current_fear + net_rate * delta, 0.0, MAX_FEAR)

	last_climate_profile = profile
	last_submerged_depth = depth_m if is_in_water else 0.0
	last_climate_rate_per_sec = climate_rate * gain_mult
	last_depth_rate_per_sec = depth_rate * gain_mult
	last_env_horror_rate_per_sec = env_bonus * gain_mult
	last_relief_rate_per_sec = relief_rate
	last_net_rate_per_sec = net_rate
	last_relief_reasons = reasons

	if not is_equal_approx(next_fear, current_fear):
		current_fear = next_fear
		fear_changed.emit(current_fear, net_rate)
	else:
		current_fear = next_fear

	return current_fear


func get_fear() -> float:
	return current_fear


func set_fear(value: float) -> void:
	var clamped: float = clampf(value, 0.0, MAX_FEAR)
	if not is_equal_approx(clamped, current_fear):
		current_fear = clamped
		fear_changed.emit(current_fear, last_net_rate_per_sec)
	else:
		current_fear = clamped


func add_fear(amount: float) -> void:
	set_fear(current_fear + amount)


func reset_fear() -> void:
	last_climate_rate_per_sec = 0.0
	last_depth_rate_per_sec = 0.0
	last_env_horror_rate_per_sec = 0.0
	last_relief_rate_per_sec = 0.0
	last_net_rate_per_sec = 0.0
	last_relief_reasons = PackedStringArray()
	set_fear(0.0)


func get_debug_snapshot() -> Dictionary:
	return {
		"fear": current_fear,
		"climate_profile": last_climate_profile,
		"submerged_depth": last_submerged_depth,
		"climate_rate": last_climate_rate_per_sec,
		"depth_rate": last_depth_rate_per_sec,
		"env_horror_rate": last_env_horror_rate_per_sec,
		"relief_rate": last_relief_rate_per_sec,
		"net_rate": last_net_rate_per_sec,
		"relief_reasons": last_relief_reasons,
		"morale_gain_mult": morale_fear_gain_multiplier,
	}
