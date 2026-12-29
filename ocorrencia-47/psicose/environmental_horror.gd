class_name EnvironmentalHorror
extends Node3D
## Terror ambiental por estado das coisas: eventos climáticos raros, proximidade de destroços e tells indiretos.
## Respeita allow_predator_and_cut das Missões 1, 2 e 3+; nunca altera regras do corte de cabo ou órbita solar.

signal mysterious_school_flee_triggered(origin: Vector3)
signal environmental_tell_triggered(cue_key: String, world_pos: Vector3, is_positional: bool)

@export var solar_eclipse_fear_rate_bonus: float = 0.14
@export var blood_moon_fear_rate_bonus: float = 0.18
@export var wreck_proximity_radius: float = 34.0
@export var wreck_dark_water_fear_bonus: float = 0.10
@export var deep_water_horror_depth_m: float = 14.0
@export var mission2_mysterious_flee_cooldown: float = 28.0
@export var mission3_ambient_tell_cooldown: float = 24.0
@export_range(0.0, 1.0, 0.05) var bio_false_alarm_chance: float = 0.35

var last_env_horror_bonus: float = 0.0
var last_rare_event_bonus: float = 0.0
var last_wreck_bonus: float = 0.0

var _player: Player = null
var _boat: Boat = null
var _ocean: Ocean = null
var _weather: WeatherSystem = null
var _map: MapController = null
var _objectives: ObjectivesManager = null
var _marine_ambient: MarineAmbient = null
var _tension_audio: TensionAudioController = null

var _tell_cooldown: float = 12.0
var _m2_flee_cooldown: float = 10.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func bind_systems(
	target_player: Player,
	target_boat: Boat,
	target_ocean: Ocean,
	target_weather: WeatherSystem,
	target_map: MapController,
	target_objectives: ObjectivesManager,
	target_ambient: MarineAmbient,
	target_audio: TensionAudioController
) -> void:
	_player = target_player
	_boat = target_boat
	_ocean = target_ocean
	_weather = target_weather
	_map = target_map
	_objectives = target_objectives
	_marine_ambient = target_ambient
	_tension_audio = target_audio


func compute_fear_rate_bonus(context: Dictionary) -> float:
	last_rare_event_bonus = 0.0
	last_wreck_bonus = 0.0
	last_env_horror_bonus = 0.0

	# Zonas habitadas (DockHub) aliviam tensão ambiental.
	if bool(context.get("on_inhabited_island", false)):
		return 0.0

	# 1. Eventos climáticos raros (leitura estritamente passiva do WeatherSystem).
	var rare_ev: int = _weather.get_active_rare_event() if _weather != null else WeatherSystem.RareEventType.NONE
	if rare_ev == WeatherSystem.RareEventType.SOLAR_ECLIPSE:
		var w_ecl: float = maxf(_weather.get_solar_eclipse_weight(), 0.35)
		last_rare_event_bonus = solar_eclipse_fear_rate_bonus * w_ecl
	elif rare_ev == WeatherSystem.RareEventType.BLOOD_MOON:
		var w_bm: float = maxf(_weather.get_blood_moon_weight(), 0.35)
		last_rare_event_bonus = blood_moon_fear_rate_bonus * w_bm

	# 2. Proximidade de destroços carregados ("estado das coisas") respeitando curva da missão.
	var mission_tier: int = _resolve_mission_tier()
	if mission_tier >= 2 and _is_player_near_loaded_wreck():
		var is_in_water: bool = bool(context.get("is_in_water", false))
		var submerged_depth: float = float(context.get("submerged_depth", 0.0))
		var climate_profile: StringName = StringName(str(context.get("climate_profile", "cloudy")))
		var dark_context: bool = (
			(is_in_water and submerged_depth >= deep_water_horror_depth_m * 0.5)
			or climate_profile == &"night_clear"
			or climate_profile == &"rain_night"
			or rare_ev != WeatherSystem.RareEventType.NONE
		)
		var base_wreck_bonus: float = wreck_dark_water_fear_bonus if dark_context else wreck_dark_water_fear_bonus * 0.55
		# Missão 2: tensão moderada; Missão 3+ / livre: bônus integral.
		last_wreck_bonus = base_wreck_bonus * (0.5 if mission_tier == 2 else 1.0)

	last_env_horror_bonus = last_rare_event_bonus + last_wreck_bonus
	return last_env_horror_bonus


func step_ambient_horror(delta: float, fear: float, context: Dictionary) -> void:
	if delta <= 0.0 or _player == null or not is_instance_valid(_player):
		return
	if bool(context.get("on_inhabited_island", false)):
		return

	var mission_tier: int = _resolve_mission_tier()
	var is_in_water: bool = bool(context.get("is_in_water", false))

	# Missão 1 (superfície): ambiência calma/baseline — sem fuga de cardumes nem ressonâncias.
	if mission_tier <= 1:
		return

	# Missão 2 (mar raso): apenas fuga misteriosa de CommonSchools, sem bioluminescente de corte nem predador.
	if mission_tier == 2:
		_m2_flee_cooldown = maxf(_m2_flee_cooldown - delta, 0.0)
		if is_in_water and _m2_flee_cooldown <= 0.0 and _is_player_near_loaded_wreck():
			_m2_flee_cooldown = mission2_mysterious_flee_cooldown
			var origin: Vector3 = _player.global_position + Vector3(0.0, -1.5, 0.0)
			if _marine_ambient != null:
				_marine_ambient.trigger_school_flee(origin, false)
			if _tension_audio != null:
				_tension_audio.emit_cue_only("audio.cues.mysterious_school_flee", origin, true)
			mysterious_school_flee_triggered.emit(origin)
			environmental_tell_triggered.emit("audio.cues.mysterious_school_flee", origin, true)
		return

	# Missão 3+ ou jogo livre: libera tells indiretos com BioluminescentSchool e ressonância grave.
	_tell_cooldown = maxf(_tell_cooldown - delta, 0.0)
	if not is_in_water or _tell_cooldown > 0.0:
		return

	var near_wreck: bool = _is_player_near_loaded_wreck()
	var depth_m: float = float(context.get("submerged_depth", 0.0))
	if not near_wreck and depth_m < deep_water_horror_depth_m and fear < 42.0:
		return

	_tell_cooldown = mission3_ambient_tell_cooldown
	var roll: float = _rng.randf()
	if _marine_ambient != null and roll < bio_false_alarm_chance and _marine_ambient.is_bioluminescent_audible():
		_marine_ambient.set_bioluminescent_role(BioluminescentSchool.SchoolRole.FALSE_ALARM)
		var bio_origin: Vector3 = _player.global_position + Vector3(_rng.randf_range(-6.0, 6.0), -1.0, _rng.randf_range(-6.0, 6.0))
		_marine_ambient.trigger_school_flee(bio_origin, true)
		environmental_tell_triggered.emit("audio.cues.bio_school_fled_silence", bio_origin, true)
	elif _tension_audio != null:
		var use_pos: bool = _rng.randf() < 0.45
		var cue_pos: Vector3 = _player.global_position + Vector3(_rng.randf_range(-18.0, 18.0), -3.0, _rng.randf_range(-18.0, 18.0))
		_tension_audio.play_unknown_resonance(cue_pos, use_pos, "audio.cues.unknown_resonance")
		environmental_tell_triggered.emit("audio.cues.unknown_resonance", cue_pos, use_pos)


func reset_state() -> void:
	last_env_horror_bonus = 0.0
	last_rare_event_bonus = 0.0
	last_wreck_bonus = 0.0
	_tell_cooldown = 12.0
	_m2_flee_cooldown = 10.0


func get_last_env_horror_bonus() -> float:
	return last_env_horror_bonus


func get_debug_snapshot() -> Dictionary:
	return {
		"env_horror_bonus": last_env_horror_bonus,
		"rare_event_bonus": last_rare_event_bonus,
		"wreck_bonus": last_wreck_bonus,
		"mission_tier": _resolve_mission_tier(),
	}


func _resolve_mission_tier() -> int:
	if _objectives == null or not is_instance_valid(_objectives):
		return 3
	if not _objectives.is_mission_active() or _objectives.active_mission == null:
		return 3
	var m: MissionData = _objectives.active_mission
	if m.allow_predator_and_cut:
		return 3
	if m.is_surface_only:
		return 1
	return 2


func _is_player_near_loaded_wreck() -> bool:
	if _player == null or not is_instance_valid(_player) or _map == null or not is_instance_valid(_map):
		return false
	var spawner: WreckSpawner = _map.get_wreck_spawner()
	if spawner == null:
		return false
	var p_xz := Vector2(_player.global_position.x, _player.global_position.z)
	var r_sq: float = wreck_proximity_radius * wreck_proximity_radius
	for w: WreckData in spawner.get_all_wrecks():
		if w == null or not spawner.is_wreck_loaded(w.wreck_id):
			continue
		var w_xz := Vector2(w.position.x, w.position.z)
		if p_xz.distance_squared_to(w_xz) <= r_sq:
			return true
	return false
