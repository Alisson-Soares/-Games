class_name PsicoseManager
extends Node3D
## Controlador de medo invisível, escalada não sequencial de psicose (1–5 antes do 6) e corte de cabo.

signal fear_changed(current_fear: float, net_rate: float)
signal psychosis_triggered(psychosis_type: PsychosisType, label: String, duration: float)
signal psychosis_ended(psychosis_type: PsychosisType)
signal marine_life_vanish_triggered(duration: float)
signal psychosis_audio_cue(cue_id: StringName, world_pos: Vector3)

enum PsychosisType {
	NONE = 0,
	MARINE_LIFE_VANISH = 1,
	VISIBILITY_DROP = 2,
	AUDIO_HALLUCINATION = 3,
	WATER_SILHOUETTES = 4,
	OXYGEN_DRAIN_SURGE = 5,
	CABLE_CUT = 6,
}

const FEAR_SYSTEM_SCRIPT := preload("res://psicose/fear_system.gd")
const TENSION_AUDIO_SCRIPT := preload("res://psicose/tension_audio_controller.gd")

@export var fear_threshold: float = 55.0
@export var min_occurrence_interval: float = 15.0
@export var check_interval_seconds: float = 2.0
@export_range(0.0, 1.0, 0.01) var base_trigger_chance: float = 0.28
@export_range(0.0, 1.0, 0.01) var max_trigger_chance: float = 0.72

@export_group("Effect Durations & Strengths")
@export var marine_vanish_duration: float = 14.0
@export var visibility_drop_duration: float = 11.0
@export var audio_cue_duration: float = 3.0
@export var silhouette_duration: float = 6.5
@export var oxygen_surge_duration: float = 10.0
@export var oxygen_surge_multiplier: float = 1.45
@export var custom_sound_streams: Array[AudioStream] = []

@onready var fear_system: Node = get_node_or_null(NodePath("FearSystem"))
@onready var predator_traces: PredatorTraces = $PredatorTraces as PredatorTraces
@onready var cable_cut_manager: CableCutManager = $CableCutManager as CableCutManager
@onready var environmental_horror: EnvironmentalHorror = $EnvironmentalHorror as EnvironmentalHorror
@onready var tension_audio: TensionAudioController = get_node_or_null(NodePath("TensionAudioController")) as TensionAudioController

var _player: Player = null
var _boat: Boat = null
var _ocean: Ocean = null
var _weather: WeatherSystem = null
var _map: MapController = null
var _objectives: ObjectivesManager = null
var _marine_ambient: MarineAmbient = null

var _rng := RandomNumberGenerator.new()
var _cooldown_timer: float = 0.0
var _check_timer: float = 0.0

var _occurred_prereq_levels: Dictionary = {}
var _active_type: PsychosisType = PsychosisType.NONE
var _last_triggered_type: PsychosisType = PsychosisType.NONE
var _active_display_timer: float = 0.0
var _visibility_timer: float = 0.0
var _oxygen_timer: float = 0.0

var _audio_player: AudioStreamPlayer3D = null
var _fallback_audio_stream: AudioStreamWAV = null
var simulation_paused: bool = false
var _mission_allows_predator_and_cut: bool = true


func _ready() -> void:
	_rng.randomize()
	if fear_system == null:
		fear_system = FEAR_SYSTEM_SCRIPT.new()
		fear_system.name = "FearSystem"
		add_child(fear_system)

	if fear_system.has_signal(&"fear_changed") and not fear_system.is_connected(&"fear_changed", _on_fear_changed):
		fear_system.connect(&"fear_changed", _on_fear_changed)

	if tension_audio == null:
		tension_audio = TENSION_AUDIO_SCRIPT.new() as TensionAudioController
		tension_audio.name = "TensionAudioController"
		add_child(tension_audio)

	_setup_audio_player()
	call_deferred(&"_auto_bind_scene_systems")


func _auto_bind_scene_systems() -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group(&"player") as Player
	if _boat == null:
		_boat = get_tree().get_first_node_in_group(&"boat") as Boat
	if _ocean == null:
		_ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean
	if _ocean != null and _marine_ambient == null:
		_marine_ambient = _ocean.get_node_or_null(NodePath("Ambient")) as MarineAmbient


func bind_systems(
	target_player: Player,
	target_boat: Boat,
	target_ocean: Ocean,
	target_weather: WeatherSystem,
	target_map: MapController,
	target_objectives: ObjectivesManager
) -> void:
	_player = target_player
	_boat = target_boat
	_ocean = target_ocean
	_weather = target_weather
	_map = target_map
	_objectives = target_objectives
	if _ocean != null:
		_marine_ambient = _ocean.get_node_or_null(NodePath("Ambient")) as MarineAmbient
	if tension_audio != null:
		tension_audio.bind_systems(_player, _marine_ambient)
	if environmental_horror != null:
		environmental_horror.bind_systems(_player, _boat, _ocean, _weather, _map, _objectives, _marine_ambient, tension_audio)


func set_simulation_paused(paused: bool) -> void:
	simulation_paused = paused


func _process(delta: float) -> void:
	if fear_system == null:
		return
	if simulation_paused:
		return

	var context: Dictionary = _build_fear_context()
	fear_system.call(&"step_fear", delta, context)

	_tick_active_effects(delta)
	_cooldown_timer = maxf(_cooldown_timer - delta, 0.0)

	var fear: float = get_fear()
	if environmental_horror != null:
		environmental_horror.step_ambient_horror(delta, fear, context)
	if fear <= fear_threshold or _cooldown_timer > 0.0:
		_check_timer = 0.0
		return

	_check_timer += delta
	if _check_timer >= maxf(check_interval_seconds, 0.25):
		_check_timer = 0.0
		var fear_ratio: float = clampf((fear - fear_threshold) / maxf(100.0 - fear_threshold, 1.0), 0.0, 1.0)
		var chance: float = lerpf(base_trigger_chance, max_trigger_chance, fear_ratio)
		if _rng.randf() <= chance:
			_trigger_next_psychosis()


func _build_fear_context() -> Dictionary:
	var climate_profile: StringName = &"cloudy"
	if _weather != null and _weather.has_method(&"get_fear_climate_profile"):
		climate_profile = _weather.get_fear_climate_profile()

	var on_boat: bool = false
	var in_cabin: bool = false
	var is_in_water: bool = false
	var submerged_depth: float = 0.0
	var on_inhabited_island: bool = false
	var near_light: bool = false

	if _player != null and is_instance_valid(_player):
		var p_pos: Vector3 = _player.global_position
		on_boat = _player.is_on_boat()
		if on_boat and _ocean != null:
			in_cabin = _ocean.is_point_inside_cabin(p_pos)
		if _player.state_machine != null:
			is_in_water = _player.state_machine.is_swimming()
		if is_in_water and _ocean != null:
			submerged_depth = maxf(_ocean.get_wave_height(p_pos) - p_pos.y, 0.0)

		if _map != null and _map.has_method(&"is_player_at_dock") and _map.is_player_at_dock(_player):
			on_inhabited_island = true

		if not on_inhabited_island and _map != null and _map.has_method(&"get_island_nodes"):
			for isl: Island in _map.get_island_nodes():
				if isl != null and isl.is_inhabited:
					var dist_xz: float = Vector2(p_pos.x - isl.global_position.x, p_pos.z - isl.global_position.z).length()
					if dist_xz <= isl.coast_radius + 4.0 and not is_in_water:
						on_inhabited_island = true
						break

		var light_radius: float = float(fear_system.get("default_light_relief_radius"))
		for light_node: Node in get_tree().get_nodes_in_group(&"fear_light_source"):
			if not (light_node is Node3D):
				continue
			var l3d: Node3D = light_node as Node3D
			if not is_instance_valid(l3d) or not l3d.visible:
				continue
			if l3d is Light3D and (l3d as Light3D).light_energy <= 0.01:
				continue
			var custom_r: Variant = l3d.get_meta(&"fear_relief_radius", light_radius)
			var r: float = float(custom_r)
			if p_pos.distance_to(l3d.global_position) <= r:
				near_light = true
				break

	var base_ctx: Dictionary = {
		"climate_profile": climate_profile,
		"is_in_water": is_in_water,
		"submerged_depth": submerged_depth,
		"on_boat": on_boat,
		"in_cabin": in_cabin,
		"on_inhabited_island": on_inhabited_island,
		"near_light": near_light,
	}
	var env_bonus: float = 0.0
	if environmental_horror != null:
		env_bonus = environmental_horror.compute_fear_rate_bonus(base_ctx)
	base_ctx["env_horror_rate_bonus"] = env_bonus
	return base_ctx


func _tick_active_effects(delta: float) -> void:
	if _visibility_timer > 0.0:
		_visibility_timer = maxf(_visibility_timer - delta, 0.0)
		if _visibility_timer <= 0.0:
			_clear_visibility_drop()

	if _oxygen_timer > 0.0:
		_oxygen_timer = maxf(_oxygen_timer - delta, 0.0)
		if _oxygen_timer <= 0.0:
			_clear_oxygen_surge()

	if _active_display_timer > 0.0:
		_active_display_timer = maxf(_active_display_timer - delta, 0.0)
		if _active_display_timer <= 0.0 and _active_type != PsychosisType.NONE:
			var ended: PsychosisType = _active_type
			_active_type = PsychosisType.NONE
			psychosis_ended.emit(ended)


func _trigger_next_psychosis() -> PsychosisType:
	var chosen: PsychosisType = _pick_next_psychosis(true)
	if chosen == PsychosisType.NONE:
		return PsychosisType.NONE
	_execute_psychosis(chosen)
	return chosen


func force_trigger_psychosis(forced_type: PsychosisType = PsychosisType.NONE) -> PsychosisType:
	if get_fear() <= fear_threshold:
		set_fear(fear_threshold + 1.0)
	var chosen: PsychosisType = forced_type
	if chosen == PsychosisType.NONE:
		chosen = _pick_next_psychosis(true)
	elif chosen == PsychosisType.CABLE_CUT:
		if not can_trigger_cable_cut():
			return PsychosisType.NONE
	if chosen == PsychosisType.NONE:
		return PsychosisType.NONE
	_execute_psychosis(chosen)
	return chosen


func _pick_next_psychosis(allow_cut: bool) -> PsychosisType:
	var predator_allowed: bool = is_predator_and_cut_allowed()
	if allow_cut and predator_allowed and can_trigger_cable_cut():
		return PsychosisType.CABLE_CUT

	var unoccurred: Array[PsychosisType] = []
	for lvl: int in [
		PsychosisType.MARINE_LIFE_VANISH,
		PsychosisType.VISIBILITY_DROP,
		PsychosisType.AUDIO_HALLUCINATION,
		PsychosisType.WATER_SILHOUETTES,
		PsychosisType.OXYGEN_DRAIN_SURGE,
	]:
		if not predator_allowed and lvl == PsychosisType.WATER_SILHOUETTES:
			continue
		if not _occurred_prereq_levels.has(lvl):
			unoccurred.append(lvl as PsychosisType)

	if not unoccurred.is_empty():
		var submerged: bool = _player != null and _player.is_head_underwater()
		var preferred: Array[PsychosisType] = []
		for t: PsychosisType in unoccurred:
			if t == PsychosisType.OXYGEN_DRAIN_SURGE and not submerged:
				continue
			preferred.append(t)
		var pool: Array[PsychosisType] = preferred if not preferred.is_empty() else unoccurred
		return pool[_rng.randi_range(0, pool.size() - 1)]

	var all_non_cut: Array[PsychosisType] = [
		PsychosisType.MARINE_LIFE_VANISH,
		PsychosisType.VISIBILITY_DROP,
		PsychosisType.AUDIO_HALLUCINATION,
		PsychosisType.WATER_SILHOUETTES,
		PsychosisType.OXYGEN_DRAIN_SURGE,
	]
	var candidates: Array[PsychosisType] = []
	for t: PsychosisType in all_non_cut:
		if not predator_allowed and t == PsychosisType.WATER_SILHOUETTES:
			continue
		if t != _last_triggered_type:
			candidates.append(t)
	if candidates.is_empty():
		return PsychosisType.AUDIO_HALLUCINATION
	return candidates[_rng.randi_range(0, candidates.size() - 1)]


func _execute_psychosis(ptype: PsychosisType) -> void:
	var duration: float = 0.0
	match ptype:
		PsychosisType.MARINE_LIFE_VANISH:
			duration = marine_vanish_duration
			_occurred_prereq_levels[int(ptype)] = true
			if _marine_ambient != null:
				_marine_ambient.set_marine_life_suppressed(true, duration)
			marine_life_vanish_triggered.emit(duration)

		PsychosisType.VISIBILITY_DROP:
			duration = visibility_drop_duration
			_occurred_prereq_levels[int(ptype)] = true
			_visibility_timer = duration
			if _weather != null and _weather.water_atmosphere != null:
				_weather.water_atmosphere.set_psychosis_visibility_drop(1.0)

		PsychosisType.AUDIO_HALLUCINATION:
			duration = audio_cue_duration
			_occurred_prereq_levels[int(ptype)] = true
			_play_audio_hallucination()

		PsychosisType.WATER_SILHOUETTES:
			duration = silhouette_duration
			_occurred_prereq_levels[int(ptype)] = true
			_spawn_water_silhouette(duration)

		PsychosisType.OXYGEN_DRAIN_SURGE:
			duration = oxygen_surge_duration
			_occurred_prereq_levels[int(ptype)] = true
			_oxygen_timer = duration
			if _player != null and _player.oxygen_system != null:
				_player.oxygen_system.set_external_drain_multiplier(oxygen_surge_multiplier)

		PsychosisType.CABLE_CUT:
			duration = 4.0
			if cable_cut_manager != null:
				cable_cut_manager.execute_cable_cut(_player)

	_active_type = ptype
	_last_triggered_type = ptype
	_active_display_timer = duration
	_cooldown_timer = min_occurrence_interval
	psychosis_triggered.emit(ptype, get_psychosis_name(ptype), duration)


func _spawn_water_silhouette(duration: float) -> void:
	if not is_predator_and_cut_allowed():
		return
	if predator_traces == null:
		return
	var p_pos: Vector3 = _player.global_position if _player != null else Vector3.ZERO
	var fwd: Vector3 = Vector3.FORWARD
	if _player != null and _player.camera_rig != null:
		fwd = -_player.camera_rig.global_transform.basis.z
	var water_y: float = _ocean.get_wave_height(p_pos) if _ocean != null else 0.0
	predator_traces.spawn_water_silhouette(p_pos, fwd, water_y, duration)


func _play_audio_hallucination() -> void:
	var p_pos: Vector3 = _player.global_position if _player != null else Vector3.ZERO
	var angle: float = _rng.randf_range(0.0, TAU)
	var dist: float = _rng.randf_range(12.0, 20.0)
	var cue_pos := Vector3(p_pos.x + cos(angle) * dist, p_pos.y - 2.0, p_pos.z + sin(angle) * dist)

	if _audio_player != null:
		_audio_player.global_position = cue_pos
		var stream: AudioStream = null
		if not custom_sound_streams.is_empty():
			stream = custom_sound_streams[_rng.randi_range(0, custom_sound_streams.size() - 1)]
		else:
			stream = _fallback_audio_stream
		if stream != null:
			_audio_player.stream = stream
			_audio_player.play()

	psychosis_audio_cue.emit(&"deep_resonance", cue_pos)


func _setup_audio_player() -> void:
	_audio_player = AudioStreamPlayer3D.new()
	_audio_player.name = "PsychosisAudioPlayer"
	if AudioServer.get_bus_index(&"SFX") != -1:
		_audio_player.bus = &"SFX"
	_audio_player.unit_size = 8.0
	_audio_player.max_distance = 35.0
	_audio_player.volume_db = -12.0
	add_child(_audio_player)
	_fallback_audio_stream = _build_eerie_pulse_wav()


func _build_eerie_pulse_wav() -> AudioStreamWAV:
	var sample_rate: int = 22050
	var duration_sec: float = 1.2
	var sample_count: int = int(float(sample_rate) * duration_sec)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i: int in range(sample_count):
		var t: float = float(i) / float(sample_rate)
		var env: float = sin(clampf(t / 0.18, 0.0, 1.0) * PI * 0.5) * exp(-t * 2.4)
		var wave: float = (sin(TAU * 68.0 * t) * 0.65 + sin(TAU * 102.0 * t) * 0.35) * env * 0.35
		var s: int = clampi(int(round(wave * 32767.0)), -32767, 32767)
		data[i * 2] = s & 0xFF
		data[i * 2 + 1] = (s >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = data
	return wav


func _clear_visibility_drop() -> void:
	if _weather != null and _weather.water_atmosphere != null:
		_weather.water_atmosphere.set_psychosis_visibility_drop(0.0)


func _clear_oxygen_surge() -> void:
	if _player != null and _player.oxygen_system != null:
		_player.oxygen_system.set_external_drain_multiplier(1.0)


func _on_fear_changed(val: float, net_rate: float) -> void:
	fear_changed.emit(val, net_rate)


func have_all_prereq_levels_occurred() -> bool:
	for lvl: int in [
		PsychosisType.MARINE_LIFE_VANISH,
		PsychosisType.VISIBILITY_DROP,
		PsychosisType.AUDIO_HALLUCINATION,
		PsychosisType.WATER_SILHOUETTES,
		PsychosisType.OXYGEN_DRAIN_SURGE,
	]:
		if not _occurred_prereq_levels.has(lvl):
			return false
	return true


func get_occurred_prereq_count() -> int:
	return _occurred_prereq_levels.size()


func set_mission_predator_and_cut_allowed(allowed: bool) -> void:
	_mission_allows_predator_and_cut = allowed


func is_predator_and_cut_allowed() -> bool:
	if not _mission_allows_predator_and_cut:
		return false
	if _objectives != null and _objectives.is_mission_active() and _objectives.active_mission != null:
		return _objectives.active_mission.allow_predator_and_cut
	return true


func can_trigger_cable_cut() -> bool:
	if not is_predator_and_cut_allowed():
		return false
	if not have_all_prereq_levels_occurred():
		return false
	if cable_cut_manager == null:
		return false
	return cable_cut_manager.can_trigger_cut(get_fear(), _player, _objectives)


func get_fear() -> float:
	if fear_system == null:
		return 0.0
	return float(fear_system.call(&"get_fear"))


func set_fear(value: float) -> void:
	if fear_system != null:
		fear_system.call(&"set_fear", value)


func add_fear(amount: float) -> void:
	if fear_system != null:
		fear_system.call(&"add_fear", amount)


func reset_fear_and_psychosis() -> void:
	if fear_system != null:
		fear_system.call(&"reset_fear")
	_cooldown_timer = 0.0
	_check_timer = 0.0
	_visibility_timer = 0.0
	_oxygen_timer = 0.0
	_active_display_timer = 0.0
	_active_type = PsychosisType.NONE
	_last_triggered_type = PsychosisType.NONE
	_occurred_prereq_levels.clear()
	_clear_visibility_drop()
	_clear_oxygen_surge()
	if _marine_ambient != null:
		_marine_ambient.reset_ambient()
	if environmental_horror != null:
		environmental_horror.reset_state()
	if tension_audio != null:
		tension_audio.reset_audio()
	if predator_traces != null:
		predator_traces.clear_silhouettes()
	if cable_cut_manager != null:
		cable_cut_manager.reset_session()


func get_tension_audio_controller() -> TensionAudioController:
	return tension_audio


func get_environmental_horror() -> EnvironmentalHorror:
	return environmental_horror


func get_marine_ambient() -> MarineAmbient:
	return _marine_ambient


func get_debug_snapshot() -> Dictionary:
	var fear_snap: Dictionary = (
		fear_system.call(&"get_debug_snapshot") as Dictionary
		if fear_system != null
		else {}
	)
	return {
		"fear_data": fear_snap,
		"active_psychosis": get_psychosis_name(_active_type),
		"active_type": _active_type,
		"cooldown_left": _cooldown_timer,
		"prereq_count": get_occurred_prereq_count(),
		"all_prereqs_done": have_all_prereq_levels_occurred(),
		"cable_cut_done": cable_cut_manager != null and cable_cut_manager.has_cut_occurred,
		"cable_cut_eligible": can_trigger_cable_cut(),
	}


static func get_psychosis_name(ptype: PsychosisType) -> String:
	match ptype:
		PsychosisType.MARINE_LIFE_VANISH:
			return LocalizationManager.t("psychosis.levels.level_1")
		PsychosisType.VISIBILITY_DROP:
			return LocalizationManager.t("psychosis.levels.level_2")
		PsychosisType.AUDIO_HALLUCINATION:
			return LocalizationManager.t("psychosis.levels.level_3")
		PsychosisType.WATER_SILHOUETTES:
			return LocalizationManager.t("psychosis.levels.level_4")
		PsychosisType.OXYGEN_DRAIN_SURGE:
			return LocalizationManager.t("psychosis.levels.level_5")
		PsychosisType.CABLE_CUT:
			return LocalizationManager.t("psychosis.levels.level_6")
		_:
			return LocalizationManager.t("psychosis.levels.none")
