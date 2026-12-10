extends Node

signal keybind_changed(action: StringName, event: InputEvent)
signal keybinds_reset()
signal debug_unlocked_changed(unlocked: bool)
signal debug_settings_changed()
signal terrain_regenerate_requested(new_seed: int)
signal oxygen_add_requested(amount: float)
signal oxygen_refill_requested()

const GAME_SCENE_PATH: String = "res://main.tscn"
const DEFAULT_MAX_ROPE_LENGTH: float = 24.0
const MIN_ROPE_LENGTH: float = 8.0
const MAX_ROPE_LENGTH: float = 150.0
const DEFAULT_MAX_OXYGEN: float = 100.0
const MIN_MAX_OXYGEN: float = 50.0
const MAX_MAX_OXYGEN: float = 500.0
const DEBUG_OXYGEN_STEP: float = 50.0
const DEFAULT_TERRAIN_SEED: int = 4701
const MIN_TERRAIN_SEED: int = 0
const MAX_TERRAIN_SEED: int = 999999
const DEFAULT_MISSION_NUMBER: int = 1
const MIN_MISSION_NUMBER: int = 1
const MAX_MISSION_NUMBER: int = 10
const PREDATOR_MIN_MISSION: int = 3
const WEATHER_DAY: int = 0
const WEATHER_NIGHT: int = 1
const WEATHER_RAIN: int = 2
const DEFAULT_WEATHER_MODE: int = WEATHER_DAY
const DEFAULT_FOG_DISTANCE: float = 115.0
const MIN_FOG_DISTANCE: float = 50.0
const MAX_FOG_DISTANCE: float = 240.0

const REMAPPABLE_ACTIONS: Array[Dictionary] = [
	{"action": &"move_forward", "label": "Avançar / Nadar frente"},
	{"action": &"move_backward", "label": "Ré / Nadar trás"},
	{"action": &"move_left", "label": "Esquerda"},
	{"action": &"move_right", "label": "Direita"},
	{"action": &"interact", "label": "Interagir (Barco / Alvo)"},
	{"action": &"swim_up", "label": "Subir na água"},
	{"action": &"dive_down", "label": "Mergulhar / Descer"},
]

var debug_unlocked: bool = false
var debug_max_rope_length: float = DEFAULT_MAX_ROPE_LENGTH
var debug_max_oxygen: float = DEFAULT_MAX_OXYGEN
var debug_terrain_seed: int = DEFAULT_TERRAIN_SEED
var debug_force_cut_on_dive: bool = false
var debug_mission_number: int = DEFAULT_MISSION_NUMBER
var debug_predator_enabled: bool = false
var debug_weather_mode: int = DEFAULT_WEATHER_MODE
var debug_fog_distance: float = DEFAULT_FOG_DISTANCE

var _default_bindings: Dictionary = {}


func _ready() -> void:
	_capture_default_bindings()


func _capture_default_bindings() -> void:
	_default_bindings.clear()
	for entry in REMAPPABLE_ACTIONS:
		var action: StringName = entry["action"]
		var saved: Array[InputEvent] = []
		if InputMap.has_action(action):
			for ev in InputMap.action_get_events(action):
				saved.append(ev.duplicate())
		_default_bindings[action] = saved


func get_remappable_actions() -> Array[Dictionary]:
	return REMAPPABLE_ACTIONS


func remap_action_key(action: StringName, source_event: InputEventKey) -> void:
	if not InputMap.has_action(action) or source_event == null:
		return

	var new_event := InputEventKey.new()
	if source_event.physical_keycode != KEY_NONE:
		new_event.physical_keycode = source_event.physical_keycode
	else:
		new_event.keycode = source_event.keycode

	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, new_event)
	keybind_changed.emit(action, new_event)


func reset_default_bindings() -> void:
	for entry in REMAPPABLE_ACTIONS:
		var action: StringName = entry["action"]
		if not InputMap.has_action(action):
			continue
		InputMap.action_erase_events(action)
		var defaults: Array = _default_bindings.get(action, [])
		for ev in defaults:
			if ev is InputEvent:
				InputMap.action_add_event(action, ev.duplicate())
	keybinds_reset.emit()


func get_action_key_label(action: StringName) -> String:
	if not InputMap.has_action(action):
		return "?"
	var events: Array[InputEvent] = InputMap.action_get_events(action)
	if events.is_empty():
		return "Sem tecla"
	var first_ev: InputEvent = events[0]
	if first_ev is InputEventKey:
		var key_ev := first_ev as InputEventKey
		var code: Key = key_ev.physical_keycode if key_ev.physical_keycode != KEY_NONE else key_ev.keycode
		if code != KEY_NONE:
			return OS.get_keycode_string(code)
	return first_ev.as_text()


func unlock_debug_mode() -> void:
	if debug_unlocked:
		return
	debug_unlocked = true
	debug_unlocked_changed.emit(true)


func set_max_rope_length(value: float) -> void:
	var clamped: float = clampf(value, MIN_ROPE_LENGTH, MAX_ROPE_LENGTH)
	if is_equal_approx(clamped, debug_max_rope_length):
		return
	debug_max_rope_length = clamped
	debug_settings_changed.emit()


func get_max_rope_length() -> float:
	return debug_max_rope_length


func reset_debug_settings() -> void:
	debug_max_rope_length = DEFAULT_MAX_ROPE_LENGTH
	debug_max_oxygen = DEFAULT_MAX_OXYGEN
	debug_terrain_seed = DEFAULT_TERRAIN_SEED
	debug_force_cut_on_dive = false
	debug_mission_number = DEFAULT_MISSION_NUMBER
	debug_predator_enabled = false
	debug_weather_mode = DEFAULT_WEATHER_MODE
	debug_fog_distance = DEFAULT_FOG_DISTANCE
	debug_settings_changed.emit()
	terrain_regenerate_requested.emit(debug_terrain_seed)


func set_force_cut_on_dive(enabled: bool) -> void:
	debug_force_cut_on_dive = enabled
	debug_settings_changed.emit()


func get_force_cut_on_dive() -> bool:
	return debug_force_cut_on_dive


func set_max_oxygen(value: float) -> void:
	var clamped: float = clampf(value, MIN_MAX_OXYGEN, MAX_MAX_OXYGEN)
	if is_equal_approx(clamped, debug_max_oxygen):
		return
	debug_max_oxygen = clamped
	debug_settings_changed.emit()


func get_max_oxygen() -> float:
	return debug_max_oxygen


func add_max_oxygen(delta_amount: float = DEBUG_OXYGEN_STEP) -> float:
	set_max_oxygen(debug_max_oxygen + delta_amount)
	return debug_max_oxygen


func request_add_oxygen(amount: float = DEBUG_OXYGEN_STEP) -> void:
	oxygen_add_requested.emit(amount)


func request_refill_oxygen() -> void:
	oxygen_refill_requested.emit()


func set_terrain_seed(new_seed: int) -> void:
	debug_terrain_seed = clampi(new_seed, MIN_TERRAIN_SEED, MAX_TERRAIN_SEED)


func get_terrain_seed() -> int:
	return debug_terrain_seed


func randomize_terrain_seed() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	debug_terrain_seed = rng.randi_range(1, MAX_TERRAIN_SEED)
	return debug_terrain_seed


func request_terrain_regenerate(seed_override: int = -1) -> void:
	if seed_override >= 0:
		set_terrain_seed(seed_override)
	terrain_regenerate_requested.emit(debug_terrain_seed)


func set_mission_number(value: int) -> void:
	var clamped: int = clampi(value, MIN_MISSION_NUMBER, MAX_MISSION_NUMBER)
	if clamped == debug_mission_number:
		return
	debug_mission_number = clamped
	debug_settings_changed.emit()


func get_mission_number() -> int:
	return debug_mission_number


func set_predator_debug_enabled(enabled: bool) -> void:
	if debug_predator_enabled == enabled:
		return
	debug_predator_enabled = enabled
	debug_settings_changed.emit()


func get_predator_debug_enabled() -> bool:
	return debug_predator_enabled


func is_predator_allowed() -> bool:
	return debug_mission_number >= PREDATOR_MIN_MISSION or debug_predator_enabled


func set_weather_mode(mode: int) -> void:
	var clamped: int = clampi(mode, WEATHER_DAY, WEATHER_RAIN)
	if clamped == debug_weather_mode:
		return
	debug_weather_mode = clamped
	debug_settings_changed.emit()


func get_weather_mode() -> int:
	return debug_weather_mode


func cycle_weather_mode() -> int:
	var next_mode: int = (debug_weather_mode + 1) % 3
	set_weather_mode(next_mode)
	return next_mode


func get_weather_display_name(mode: int = -1) -> String:
	var target: int = debug_weather_mode if mode < 0 else mode
	match target:
		WEATHER_NIGHT:
			return "Noite"
		WEATHER_RAIN:
			return "Chuva"
		_:
			return "Dia"


func set_fog_distance(dist: float) -> void:
	var clamped: float = clampf(dist, MIN_FOG_DISTANCE, MAX_FOG_DISTANCE)
	if is_equal_approx(clamped, debug_fog_distance):
		return
	debug_fog_distance = clamped
	debug_settings_changed.emit()


func get_fog_distance() -> float:
	return debug_fog_distance
