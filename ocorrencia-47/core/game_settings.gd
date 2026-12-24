class_name GameSettings
extends Node
## Configurações persistentes de controles, vídeo, áudio e acessibilidade.

signal settings_changed()
signal controls_changed()
signal language_changed(language_code: String)
signal metrics_changed(speed_metric_id: String, depth_metric_id: String)

const CONFIG_PATH := "user://game_settings.cfg"
const DEFAULT_LANGUAGE: String = "pt-br"

const REMAPPABLE_ACTIONS: Array[Dictionary] = [
	{"action": &"move_forward", "label_key": "controls.actions.move_forward"},
	{"action": &"move_backward", "label_key": "controls.actions.move_backward"},
	{"action": &"move_left", "label_key": "controls.actions.move_left"},
	{"action": &"move_right", "label_key": "controls.actions.move_right"},
	{"action": &"sprint", "label_key": "controls.actions.sprint"},
	{"action": &"jump", "label_key": "controls.actions.jump"},
	{"action": &"swim_up", "label_key": "controls.actions.swim_up"},
	{"action": &"swim_down", "label_key": "controls.actions.swim_down"},
	{"action": &"interact", "label_key": "controls.actions.interact"},
	{"action": &"toggle_camera", "label_key": "controls.actions.toggle_camera"},
	{"action": &"toggle_headlight", "label_key": "controls.actions.toggle_headlight"},
	{"action": &"toggle_siren", "label_key": "controls.actions.toggle_siren"},
	{"action": &"toggle_autopilot", "label_key": "controls.actions.toggle_autopilot"},
]

const DEFAULT_FALLBACK_KEYS: Dictionary = {
	&"toggle_headlight": KEY_1,
	&"toggle_siren": KEY_2,
	&"toggle_autopilot": KEY_T,
}

const MIN_BRIGHTNESS: float = 0.65
const MAX_BRIGHTNESS: float = 1.50
const DEFAULT_BRIGHTNESS: float = 1.0

@export var camera_sensitivity: float = 1.0
@export var screen_shake_enabled: bool = true
@export var subtitles_enabled: bool = false
@export var unlimited_oxygen_enabled: bool = false
@export var debug_mode_enabled: bool = false

var language: String = DEFAULT_LANGUAGE
var speed_metric: String = NavigationMetrics.DEFAULT_SPEED_METRIC
var depth_metric: String = NavigationMetrics.DEFAULT_DEPTH_METRIC
var fullscreen_enabled: bool = false
var brightness: float = DEFAULT_BRIGHTNESS
var bus_volumes: Dictionary = {
	"Master": 1.0,
	"Ambient": 0.85,
	"SFX": 0.90,
	"Voices": 0.95,
}

var _default_keys: Dictionary = {}
var _weather_ref: WeatherSystem = null


func _ready() -> void:
	_ensure_required_input_actions()
	_capture_default_controls()
	_ensure_audio_buses()
	load_from_disk()
	language = LocalizationManager.set_language(language)
	speed_metric = NavigationMetrics.set_speed_metric(speed_metric)
	depth_metric = NavigationMetrics.set_depth_metric(depth_metric)


func _ensure_required_input_actions() -> void:
	for action_name: StringName in DEFAULT_FALLBACK_KEYS.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		if get_action_keycode(action_name) == KEY_NONE:
			var fallback_key: Key = DEFAULT_FALLBACK_KEYS[action_name] as Key
			_set_action_key(action_name, fallback_key)


func _capture_default_controls() -> void:
	if not _default_keys.is_empty():
		return
	for entry: Dictionary in REMAPPABLE_ACTIONS:
		var action_name: StringName = entry["action"]
		var keycode: Key = KEY_NONE
		for ev: InputEvent in InputMap.action_get_events(action_name):
			if ev is InputEventKey:
				var kev: InputEventKey = ev as InputEventKey
				keycode = kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode
				break
		_default_keys[action_name] = int(keycode)


func _ensure_audio_buses() -> void:
	for bus_name: String in ["Ambient", "SFX", "Voices"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx: int = AudioServer.get_bus_count() - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, &"Master")


func get_action_keycode(action_name: StringName) -> Key:
	for ev: InputEvent in InputMap.action_get_events(action_name):
		if ev is InputEventKey:
			var kev: InputEventKey = ev as InputEventKey
			return kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode
	return KEY_NONE


func get_action_key_label(action_name: StringName) -> String:
	var keycode: Key = get_action_keycode(action_name)
	if keycode == KEY_NONE:
		return LocalizationManager.t("controls.unbound", {}, "---")
	return OS.get_keycode_string(keycode)


func get_action_label(action_name: StringName) -> String:
	for entry: Dictionary in REMAPPABLE_ACTIONS:
		if entry["action"] == action_name:
			var label_key: String = str(entry.get("label_key", ""))
			if not label_key.is_empty():
				return LocalizationManager.t(label_key, {}, String(action_name))
	return String(action_name)


func set_language(lang_code: String, persist: bool = true) -> String:
	var resolved: String = LocalizationManager.set_language(lang_code)
	var changed: bool = language != resolved
	language = resolved
	if persist:
		save_to_disk()
	if changed:
		language_changed.emit(language)
		settings_changed.emit()
	return language


func get_language() -> String:
	return language


func set_speed_metric(metric_id: String, persist: bool = true) -> String:
	var resolved: String = NavigationMetrics.set_speed_metric(metric_id)
	var changed: bool = speed_metric != resolved
	speed_metric = resolved
	if persist:
		save_to_disk()
	if changed:
		metrics_changed.emit(speed_metric, depth_metric)
		settings_changed.emit()
	return speed_metric


func set_depth_metric(metric_id: String, persist: bool = true) -> String:
	var resolved: String = NavigationMetrics.set_depth_metric(metric_id)
	var changed: bool = depth_metric != resolved
	depth_metric = resolved
	if persist:
		save_to_disk()
	if changed:
		metrics_changed.emit(speed_metric, depth_metric)
		settings_changed.emit()
	return depth_metric


func get_speed_metric() -> String:
	return speed_metric


func get_depth_metric() -> String:
	return depth_metric


func restore_default_metrics() -> void:
	var changed: bool = (
		speed_metric != NavigationMetrics.DEFAULT_SPEED_METRIC
		or depth_metric != NavigationMetrics.DEFAULT_DEPTH_METRIC
	)
	NavigationMetrics.restore_defaults()
	speed_metric = NavigationMetrics.get_speed_metric_id()
	depth_metric = NavigationMetrics.get_depth_metric_id()
	save_to_disk()
	if changed:
		metrics_changed.emit(speed_metric, depth_metric)
	settings_changed.emit()


func rebind_action(action_name: StringName, new_keycode: Key) -> Dictionary:
	if new_keycode == KEY_NONE or new_keycode == KEY_ESCAPE:
		return {"ok": false, "swapped": &""}

	var old_keycode: Key = get_action_keycode(action_name)
	var swapped_action: StringName = &""

	for entry: Dictionary in REMAPPABLE_ACTIONS:
		var other_action: StringName = entry["action"]
		if other_action == action_name:
			continue
		if _actions_can_share_key(action_name, other_action):
			continue
		if get_action_keycode(other_action) == new_keycode:
			swapped_action = other_action
			if old_keycode != KEY_NONE:
				_set_action_key(other_action, old_keycode)
			break

	_set_action_key(action_name, new_keycode)
	save_to_disk()
	controls_changed.emit()
	settings_changed.emit()
	return {"ok": true, "swapped": swapped_action}


func _actions_can_share_key(a: StringName, b: StringName) -> bool:
	# Walking (jump) e Swimming (swim_up) são estados mutuamente exclusivos.
	return (a == &"jump" and b == &"swim_up") or (a == &"swim_up" and b == &"jump")


func _set_action_key(action_name: StringName, keycode: Key) -> void:
	if not InputMap.has_action(action_name):
		return
	for ev: InputEvent in InputMap.action_get_events(action_name).duplicate():
		if ev is InputEventKey:
			InputMap.action_erase_event(action_name, ev)
	var key_event := InputEventKey.new()
	key_event.physical_keycode = keycode
	InputMap.action_add_event(action_name, key_event)


func restore_default_controls() -> void:
	_capture_default_controls()
	for action_name: StringName in _default_keys.keys():
		var default_key: Key = _default_keys[action_name] as Key
		if default_key != KEY_NONE:
			_set_action_key(action_name, default_key)
	save_to_disk()
	controls_changed.emit()
	settings_changed.emit()


func set_fullscreen(enabled: bool) -> void:
	fullscreen_enabled = enabled
	_apply_fullscreen()
	save_to_disk()
	settings_changed.emit()


func set_brightness(value: float) -> void:
	brightness = clampf(value, MIN_BRIGHTNESS, MAX_BRIGHTNESS)
	_apply_brightness()
	save_to_disk()
	settings_changed.emit()


func restore_default_video() -> void:
	fullscreen_enabled = false
	brightness = DEFAULT_BRIGHTNESS
	_apply_fullscreen()
	_apply_brightness()
	save_to_disk()
	settings_changed.emit()


func set_bus_volume(bus_name: String, linear_value: float) -> void:
	var clamped: float = clampf(linear_value, 0.0, 1.0)
	bus_volumes[bus_name] = clamped
	_apply_audio_bus(bus_name, clamped)
	save_to_disk()
	settings_changed.emit()


func get_bus_volume(bus_name: String) -> float:
	return float(bus_volumes.get(bus_name, 1.0))


func restore_default_audio() -> void:
	bus_volumes = {
		"Master": 1.0,
		"Ambient": 0.85,
		"SFX": 0.90,
		"Voices": 0.95,
	}
	_apply_all_audio()
	save_to_disk()
	settings_changed.emit()


func apply_all(weather: WeatherSystem = null) -> void:
	if weather != null:
		_weather_ref = weather
	_ensure_audio_buses()
	_apply_fullscreen()
	_apply_brightness()
	_apply_all_audio()


func _apply_fullscreen() -> void:
	if DisplayServer.get_name().to_lower().contains("headless"):
		return
	var target_mode: DisplayServer.WindowMode = (
		DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen_enabled else DisplayServer.WINDOW_MODE_WINDOWED
	)
	if DisplayServer.window_get_mode() != target_mode:
		DisplayServer.window_set_mode(target_mode)


func _apply_brightness() -> void:
	if _weather_ref != null and _weather_ref.has_method(&"set_brightness"):
		_weather_ref.call(&"set_brightness", brightness)


func _apply_all_audio() -> void:
	_ensure_audio_buses()
	for bus_name: String in bus_volumes.keys():
		_apply_audio_bus(bus_name, float(bus_volumes[bus_name]))


func _apply_audio_bus(bus_name: String, linear_value: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	AudioServer.set_bus_mute(idx, linear_value <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear_value, 0.0001)))


func save_to_disk() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("general", "language", language)
	cfg.set_value("metrics", "speed_metric", speed_metric)
	cfg.set_value("metrics", "depth_metric", depth_metric)
	for entry: Dictionary in REMAPPABLE_ACTIONS:
		var action_name: StringName = entry["action"]
		cfg.set_value("controls", String(action_name), int(get_action_keycode(action_name)))
	cfg.set_value("video", "fullscreen", fullscreen_enabled)
	cfg.set_value("video", "brightness", brightness)
	for bus_name: String in bus_volumes.keys():
		cfg.set_value("audio", bus_name, float(bus_volumes[bus_name]))
	cfg.save(CONFIG_PATH)


func load_from_disk() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		language = LocalizationManager.set_language(DEFAULT_LANGUAGE)
		speed_metric = NavigationMetrics.set_speed_metric(NavigationMetrics.DEFAULT_SPEED_METRIC)
		depth_metric = NavigationMetrics.set_depth_metric(NavigationMetrics.DEFAULT_DEPTH_METRIC)
		return
	var loaded_lang: String = str(cfg.get_value("general", "language", DEFAULT_LANGUAGE))
	language = LocalizationManager.set_language(loaded_lang)
	var loaded_speed_metric: String = str(cfg.get_value("metrics", "speed_metric", NavigationMetrics.DEFAULT_SPEED_METRIC))
	var loaded_depth_metric: String = str(cfg.get_value("metrics", "depth_metric", NavigationMetrics.DEFAULT_DEPTH_METRIC))
	speed_metric = NavigationMetrics.set_speed_metric(loaded_speed_metric)
	depth_metric = NavigationMetrics.set_depth_metric(loaded_depth_metric)
	for entry: Dictionary in REMAPPABLE_ACTIONS:
		var action_name: StringName = entry["action"]
		if cfg.has_section_key("controls", String(action_name)):
			var loaded_key: Key = int(cfg.get_value("controls", String(action_name), 0)) as Key
			if loaded_key != KEY_NONE and loaded_key != KEY_ESCAPE:
				_set_action_key(action_name, loaded_key)
	fullscreen_enabled = bool(cfg.get_value("video", "fullscreen", false))
	brightness = clampf(float(cfg.get_value("video", "brightness", DEFAULT_BRIGHTNESS)), MIN_BRIGHTNESS, MAX_BRIGHTNESS)
	for bus_name: String in ["Master", "Ambient", "SFX", "Voices"]:
		if cfg.has_section_key("audio", bus_name):
			bus_volumes[bus_name] = clampf(float(cfg.get_value("audio", bus_name, 1.0)), 0.0, 1.0)
