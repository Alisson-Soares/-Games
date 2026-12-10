extends CanvasLayer
class_name InGameDebugPanel

const KONAMI_SEQUENCE: Array[Key] = [
	KEY_W, KEY_W, KEY_S, KEY_S,
	KEY_A, KEY_D, KEY_A, KEY_D,
	KEY_Z, KEY_X,
]

@export var weather_system: Node3D
@export var camera_controller: Node3D
@export var boat: Node3D

var _settings: Node
var _panel: PanelContainer
var _modules_container: VBoxContainer
var _weather_status_label: Label
var _weather_buttons: Array[Button] = []
var _deck_water_label: Label
var _konami_index: int = 0


func _ready() -> void:
	layer = 2
	if weather_system == null:
		weather_system = get_node_or_null("../WeatherSystem") as Node3D
	if camera_controller == null:
		camera_controller = get_node_or_null("../CameraRig") as Node3D
	if boat == null:
		boat = get_node_or_null("../Boat") as Node3D

	_settings = get_node_or_null("/root/GameSettings")
	if _settings != null and _settings.has_signal("debug_settings_changed"):
		if not _settings.debug_settings_changed.is_connected(_sync_weather_ui):
			_settings.debug_settings_changed.connect(_sync_weather_ui)

	if weather_system != null and weather_system.has_signal("weather_changed"):
		if not weather_system.weather_changed.is_connected(_on_weather_system_changed):
			weather_system.weather_changed.connect(_on_weather_system_changed)

	_build_panel_ui()
	_sync_weather_ui()
	_sync_deck_water_ui()


func _process(_delta: float) -> void:
	if _panel != null and _panel.visible:
		_sync_deck_water_ui()


func _build_panel_ui() -> void:
	_panel = PanelContainer.new()
	_panel.name = "DebugPanel"
	_panel.visible = false
	_panel.offset_left = 18.0
	_panel.offset_top = 88.0
	_panel.custom_minimum_size = Vector2(290.0, 0.0)

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.12, 0.88)
	style.border_color = Color(0.95, 0.76, 0.30, 0.75)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_top = 10
	style.content_margin_right = 12
	style.content_margin_bottom = 12
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 8)
	_panel.add_child(root_vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	root_vbox.add_child(header)

	var title_lbl := Label.new()
	title_lbl.text = "DEBUG MODE (F3)"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.modulate = Color(1.0, 0.84, 0.38, 1.0)
	header.add_child(title_lbl)

	var close_btn := Button.new()
	close_btn.text = "Fechar"
	close_btn.custom_minimum_size = Vector2(68.0, 26.0)
	close_btn.pressed.connect(set_panel_open.bind(false))
	header.add_child(close_btn)

	var sep := HSeparator.new()
	root_vbox.add_child(sep)

	_modules_container = VBoxContainer.new()
	_modules_container.add_theme_constant_override("separation", 8)
	root_vbox.add_child(_modules_container)

	_build_weather_module()
	_build_deck_water_module()


func _build_weather_module() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)

	_weather_status_label = Label.new()
	_weather_status_label.text = "Clima atual: Dia"
	box.add_child(_weather_status_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
	box.add_child(btn_row)

	var labels: Array[String] = ["Dia", "Noite", "Chuva"]
	_weather_buttons.clear()
	for idx in range(labels.size()):
		var btn := Button.new()
		btn.text = labels[idx]
		btn.toggle_mode = true
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 30.0)
		btn.pressed.connect(_select_weather.bind(idx))
		btn_row.add_child(btn)
		_weather_buttons.append(btn)

	var cycle_btn := Button.new()
	cycle_btn.text = "Trocar Clima (F6)"
	cycle_btn.custom_minimum_size = Vector2(0.0, 30.0)
	cycle_btn.pressed.connect(_cycle_weather)
	box.add_child(cycle_btn)

	var hint_lbl := Label.new()
	hint_lbl.text = "F3: painel | F6: trocar | -/+: névoa"
	hint_lbl.modulate = Color(0.74, 0.86, 0.94, 0.9)
	box.add_child(hint_lbl)

	add_debug_module("Clima / Ambiente", box)


func _build_deck_water_module() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)

	_deck_water_label = Label.new()
	_deck_water_label.text = "Água no convés: 0%"
	box.add_child(_deck_water_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
	box.add_child(btn_row)

	var wave_btn := Button.new()
	wave_btn.text = "Onda no barco (+45%)"
	wave_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wave_btn.custom_minimum_size = Vector2(0.0, 30.0)
	wave_btn.pressed.connect(_on_inject_debug_wave)
	btn_row.add_child(wave_btn)

	var drain_btn := Button.new()
	drain_btn.text = "Drenar"
	drain_btn.custom_minimum_size = Vector2(72.0, 30.0)
	drain_btn.pressed.connect(_on_drain_deck_water)
	btn_row.add_child(drain_btn)

	add_debug_module("Água no Barco", box)


func add_debug_module(title: String, content: Control) -> void:
	if _modules_container == null or content == null:
		return
	var section_lbl := Label.new()
	section_lbl.text = title
	section_lbl.modulate = Color(0.75, 0.90, 1.0, 1.0)
	_modules_container.add_child(section_lbl)
	_modules_container.add_child(content)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	var code: Key = key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode
	if code == KEY_NONE:
		return

	_process_konami_key(code)

	var debug_ok: bool = _settings != null and _settings.get("debug_unlocked") == true
	if code == KEY_F3 and debug_ok:
		set_panel_open(not _panel.visible)
		get_viewport().set_input_as_handled()
		return

	if code == KEY_ESCAPE and _panel != null and _panel.visible:
		set_panel_open(false)
		get_viewport().set_input_as_handled()


func _process_konami_key(code: Key) -> void:
	if code == KONAMI_SEQUENCE[_konami_index]:
		_konami_index += 1
		if _konami_index >= KONAMI_SEQUENCE.size():
			_konami_index = 0
			if _settings != null and _settings.has_method("unlock_debug_mode"):
				_settings.unlock_debug_mode()
			set_panel_open(true)
	else:
		_konami_index = 1 if code == KONAMI_SEQUENCE[0] else 0


func set_panel_open(open: bool) -> void:
	if _panel == null:
		return
	_panel.visible = open
	if open:
		_sync_weather_ui()
		_sync_deck_water_ui()
	if camera_controller != null and camera_controller.has_method("set_mouse_captured"):
		camera_controller.set_mouse_captured(not open)


func _select_weather(mode: int) -> void:
	var clamped: int = clampi(mode, 0, 2)
	if _settings != null and _settings.has_method("set_weather_mode"):
		_settings.set_weather_mode(clamped)
	if weather_system != null and weather_system.has_method("set_weather"):
		weather_system.set_weather(clamped, false)
	_sync_weather_ui()


func _cycle_weather() -> void:
	var next_mode: int = 0
	if _settings != null and _settings.has_method("cycle_weather_mode"):
		next_mode = int(_settings.cycle_weather_mode())
	elif weather_system != null and weather_system.has_method("cycle_weather"):
		next_mode = int(weather_system.cycle_weather())

	if weather_system != null and weather_system.has_method("set_weather"):
		weather_system.set_weather(next_mode, false)
	_sync_weather_ui()


func _on_weather_system_changed(_new_state: int) -> void:
	_sync_weather_ui()


func _sync_weather_ui() -> void:
	var mode: int = 0
	var mode_name: String = "Dia"
	if _settings != null and _settings.has_method("get_weather_mode"):
		mode = clampi(int(_settings.get_weather_mode()), 0, 2)
		if _settings.has_method("get_weather_display_name"):
			mode_name = str(_settings.get_weather_display_name(mode))
	elif weather_system != null and weather_system.has_method("get_weather_name"):
		mode = clampi(int(weather_system.get("current_weather")), 0, 2)
		mode_name = str(weather_system.get_weather_name())

	if _weather_status_label != null:
		_weather_status_label.text = "Clima atual: %s" % mode_name

	for idx in range(_weather_buttons.size()):
		var btn: Button = _weather_buttons[idx]
		if btn != null:
			btn.set_pressed_no_signal(idx == mode)


func _get_deck_water() -> Node:
	if boat == null:
		return null
	if boat.has_method("get_deck_water_system"):
		return boat.get_deck_water_system() as Node
	return boat.get_node_or_null("DeckWaterSystem")


func _on_inject_debug_wave() -> void:
	var deck_water: Node = _get_deck_water()
	if deck_water != null and deck_water.has_method("inject_debug_wave"):
		deck_water.inject_debug_wave(0.45)
	_sync_deck_water_ui()


func _on_drain_deck_water() -> void:
	var deck_water: Node = _get_deck_water()
	if deck_water != null and deck_water.has_method("drain_immediately"):
		deck_water.drain_immediately()
	_sync_deck_water_ui()


func _sync_deck_water_ui() -> void:
	if _deck_water_label == null:
		return
	var level: float = 0.0
	var deck_water: Node = _get_deck_water()
	if deck_water != null and deck_water.has_method("get_water_level"):
		level = float(deck_water.get_water_level())
	_deck_water_label.text = "Água no convés: %d%%" % int(roundf(clampf(level, 0.0, 1.0) * 100.0))
