class_name DebugPanel
extends CanvasLayer
## Ferramentas de teste e inspeção ativadas pelo código de debug (wwssadadzx).

const ACTIVATION_CODE: String = "wwssadadzx"

var _weather: WeatherSystem = null
var _player: Player = null
var _map: MapController = null

var _code_buffer: String = ""
var _panel_open: bool = false

var _overlay_root: Control = null
var _panel_container: PanelContainer = null
var _weather_title_label: Label = null
var _metrics_label: Label = null
var _hint_label: Label = null
var _option_labels: Dictionary = {}


func _ready() -> void:
	layer = 20
	_build_ui()
	set_panel_open(false)


func bind_systems(
	target_weather: WeatherSystem,
	target_player: Player = null,
	target_map: MapController = null
) -> void:
	_weather = target_weather
	_player = target_player
	_map = target_map
	if _weather != null and not _weather.weather_changed.is_connected(_on_weather_changed):
		_weather.weather_changed.connect(_on_weather_changed)
	_refresh_readout()


func is_open() -> bool:
	return _panel_open


func set_panel_open(open: bool) -> void:
	_panel_open = open
	if _overlay_root != null:
		_overlay_root.visible = open
	if open:
		_refresh_readout()


func toggle_panel() -> void:
	set_panel_open(not _panel_open)


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if not key_ev.pressed or key_ev.echo:
			return

		var ch: String = _extract_alpha_char(key_ev)
		if ch != "":
			_push_code_char(ch)

		if not _panel_open:
			return

		if key_ev.physical_keycode == KEY_F3:
			toggle_panel()
		elif key_ev.physical_keycode == KEY_1 or key_ev.physical_keycode == KEY_KP_1:
			_select_weather(WeatherSystem.WeatherState.DAY)
		elif key_ev.physical_keycode == KEY_2 or key_ev.physical_keycode == KEY_KP_2:
			_select_weather(WeatherSystem.WeatherState.NIGHT)
		elif key_ev.physical_keycode == KEY_3 or key_ev.physical_keycode == KEY_KP_3:
			_select_weather(WeatherSystem.WeatherState.RAIN)
		return

	if _panel_open and event is InputEventMouseButton and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			for state_val: int in _option_labels.keys():
				var lbl: Label = _option_labels[state_val] as Label
				if lbl != null and lbl.get_global_rect().has_point(mb.position):
					_select_weather(state_val as WeatherSystem.WeatherState)
					break


func _process(_delta: float) -> void:
	if not _panel_open:
		return
	_refresh_readout()


func _push_code_char(ch: String) -> void:
	_code_buffer += ch
	var max_len: int = ACTIVATION_CODE.length()
	if _code_buffer.length() > max_len:
		_code_buffer = _code_buffer.substr(_code_buffer.length() - max_len, max_len)
	if _code_buffer == ACTIVATION_CODE:
		_code_buffer = ""
		toggle_panel()


func _extract_alpha_char(key_ev: InputEventKey) -> String:
	var code: int = key_ev.unicode
	if code >= 65 and code <= 90:
		code += 32
	if code >= 97 and code <= 122:
		return char(code)
	var pk: int = key_ev.physical_keycode
	if pk >= KEY_A and pk <= KEY_Z:
		return char(97 + (pk - KEY_A))
	return ""


func _select_weather(state: WeatherSystem.WeatherState) -> void:
	if _weather == null:
		return
	_weather.set_weather(state, false)
	_refresh_readout()


func _on_weather_changed(_new_state: WeatherSystem.WeatherState, _state_name: String) -> void:
	_refresh_readout()


func _refresh_readout() -> void:
	if _weather_title_label == null:
		return

	var active_state: WeatherSystem.WeatherState = (
		_weather.current_weather
		if _weather != null
		else WeatherSystem.WeatherState.DAY
	)
	var active_name: String = _weather.get_weather_name(active_state) if _weather != null else "Dia"
	_weather_title_label.text = "DEBUG CLIMA — Ativo: %s" % active_name

	for state_val: int in _option_labels.keys():
		var lbl: Label = _option_labels[state_val] as Label
		if lbl == null:
			continue
		var selected: bool = int(active_state) == state_val
		lbl.modulate = Color(0.55, 0.88, 0.96, 1.0) if selected else Color(0.70, 0.75, 0.80, 0.85)

	var fps: int = int(Engine.get_frames_per_second())
	var atmo_text: String = "Superfície"
	if _weather != null and _weather.water_atmosphere != null and _weather.water_atmosphere.is_underwater():
		atmo_text = "Submerso (%.1fm)" % _weather.water_atmosphere.get_submersion_depth()
	var seed_text: String = str(_map.get_world_seed()) if _map != null else "-"

	if _metrics_label != null:
		_metrics_label.text = "FPS: %d | %s | Seed: %s" % [fps, atmo_text, seed_text]


func _build_ui() -> void:
	_overlay_root = Control.new()
	_overlay_root.name = "DebugOverlayRoot"
	_overlay_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay_root)

	_panel_container = PanelContainer.new()
	_panel_container.name = "DebugPanelBox"
	_panel_container.position = Vector2(16.0, 16.0)
	_panel_container.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var box_style := StyleBoxFlat.new()
	box_style.bg_color = Color(0.04, 0.06, 0.09, 0.80)
	box_style.border_width_left = 1
	box_style.border_width_top = 1
	box_style.border_width_right = 1
	box_style.border_width_bottom = 1
	box_style.border_color = Color(0.28, 0.38, 0.46, 0.70)
	box_style.corner_radius_top_left = 4
	box_style.corner_radius_top_right = 4
	box_style.corner_radius_bottom_right = 4
	box_style.corner_radius_bottom_left = 4
	_panel_container.add_theme_stylebox_override(&"panel", box_style)
	_overlay_root.add_child(_panel_container)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override(&"margin_left", 12)
	margin.add_theme_constant_override(&"margin_right", 12)
	margin.add_theme_constant_override(&"margin_top", 10)
	margin.add_theme_constant_override(&"margin_bottom", 10)
	_panel_container.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override(&"separation", 6)
	margin.add_child(vbox)

	_weather_title_label = Label.new()
	_weather_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weather_title_label.text = "DEBUG CLIMA — Ativo: Dia"
	vbox.add_child(_weather_title_label)

	var options_row := HBoxContainer.new()
	options_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	options_row.add_theme_constant_override(&"separation", 12)
	vbox.add_child(options_row)

	_option_labels.clear()
	_add_weather_option(options_row, WeatherSystem.WeatherState.DAY, "[1] Dia")
	_add_weather_option(options_row, WeatherSystem.WeatherState.NIGHT, "[2] Noite")
	_add_weather_option(options_row, WeatherSystem.WeatherState.RAIN, "[3] Chuva")

	_metrics_label = Label.new()
	_metrics_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_metrics_label.text = "FPS: 0 | Superfície | Seed: -"
	vbox.add_child(_metrics_label)

	_hint_label = Label.new()
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.modulate = Color(0.68, 0.74, 0.80, 0.82)
	_hint_label.text = "Teclas 1/2/3 ou clique (Esc) | F3 ou wwssadadzx fecha"
	vbox.add_child(_hint_label)


func _add_weather_option(parent_row: HBoxContainer, state: WeatherSystem.WeatherState, text: String) -> void:
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = text
	parent_row.add_child(lbl)
	_option_labels[int(state)] = lbl
