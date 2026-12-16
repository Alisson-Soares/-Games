class_name ControlsMenu
extends VBoxContainer
## Menu 1 (Escolhas): remapeamento de teclas de atalho sem conflitos acidentais.

const SETTINGS_SCRIPT := preload("res://core/game_settings.gd")

var _settings: GameSettings = null
var _capturing_action: StringName = &""
var _action_labels: Dictionary = {}
var _action_buttons: Dictionary = {}
var _header_label: Label = null
var _hint_label: Label = null
var _status_label: Label = null
var _restore_btn: Button = null


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)
	_build_ui()
	LocalizationManager.connect_language_changed(_on_language_changed)
	_apply_localized_texts()


func _exit_tree() -> void:
	LocalizationManager.disconnect_language_changed(_on_language_changed)


func bind_settings(settings: GameSettings) -> void:
	_settings = settings
	if _settings != null and not _settings.controls_changed.is_connected(refresh_bindings):
		_settings.controls_changed.connect(refresh_bindings)
	refresh_bindings()


func _build_ui() -> void:
	_header_label = Label.new()
	_header_label.text = LocalizationManager.t("controls.header")
	_header_label.add_theme_font_size_override("font_size", 16)
	_header_label.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	add_child(_header_label)

	_hint_label = Label.new()
	_hint_label.text = LocalizationManager.t("controls.hint")
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_font_size_override("font_size", 12)
	_hint_label.add_theme_color_override("font_color", Color(0.64, 0.74, 0.82, 0.92))
	add_child(_hint_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var list_box := VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 6)
	scroll.add_child(list_box)

	for entry: Dictionary in SETTINGS_SCRIPT.REMAPPABLE_ACTIONS:
		var action_name: StringName = entry["action"]
		var label_key: String = str(entry.get("label_key", ""))
		var action_label: String = LocalizationManager.t(label_key, {}, String(action_name))

		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 12)
		list_box.add_child(row)

		var lbl := Label.new()
		lbl.text = action_label
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", Color(0.86, 0.90, 0.94, 1.0))
		row.add_child(lbl)
		_action_labels[action_name] = lbl

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(168, 32)
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(start_rebind.bind(action_name))
		row.add_child(btn)
		_action_buttons[action_name] = btn

	var footer := HBoxContainer.new()
	footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_theme_constant_override("separation", 12)
	add_child(footer)

	_status_label = Label.new()
	_status_label.text = LocalizationManager.t("controls.status_ready")
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", Color(0.68, 0.80, 0.88, 0.95))
	footer.add_child(_status_label)

	_restore_btn = Button.new()
	_restore_btn.text = LocalizationManager.t("common.restore_default")
	_restore_btn.custom_minimum_size = Vector2(150, 34)
	_restore_btn.focus_mode = Control.FOCUS_NONE
	_restore_btn.pressed.connect(_on_restore_pressed)
	footer.add_child(_restore_btn)


func start_rebind(action_name: StringName) -> void:
	_capturing_action = action_name
	refresh_bindings()
	if _status_label != null:
		_status_label.text = LocalizationManager.t("controls.status_press_new_key")


func is_capturing_key() -> bool:
	return _capturing_action != &""


func cancel_capture() -> void:
	if _capturing_action == &"":
		return
	_capturing_action = &""
	refresh_bindings()
	if _status_label != null:
		_status_label.text = LocalizationManager.t("controls.status_cancelled")


func consume_capture_event(event: InputEventKey) -> bool:
	if _capturing_action == &"":
		return false
	if not event.pressed or event.echo:
		return true

	var keycode: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if keycode == KEY_ESCAPE:
		cancel_capture()
		return true
	if keycode in [KEY_NONE, KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_CAPSLOCK]:
		return true

	var target_action: StringName = _capturing_action
	_capturing_action = &""
	if _settings != null:
		var result: Dictionary = _settings.rebind_action(target_action, keycode)
		refresh_bindings()
		var swapped: StringName = result.get("swapped", &"")
		if _status_label != null:
			if swapped != &"":
				var swapped_label: String = _settings.get_action_label(swapped) if _settings.has_method(&"get_action_label") else String(swapped)
				_status_label.text = LocalizationManager.t("controls.status_swapped", {
					"key": OS.get_keycode_string(keycode),
					"swapped": swapped_label,
				})
			else:
				_status_label.text = LocalizationManager.t("controls.status_updated", {
					"key": OS.get_keycode_string(keycode),
				})
	return true


func refresh_bindings() -> void:
	for action_name: StringName in _action_buttons.keys():
		var btn: Button = _action_buttons[action_name] as Button
		if btn == null:
			continue
		if _capturing_action == action_name:
			btn.text = LocalizationManager.t("controls.capturing_button")
		elif _settings != null:
			btn.text = _settings.get_action_key_label(action_name)
		else:
			btn.text = LocalizationManager.t("controls.unbound", {}, "---")


func _on_language_changed(_lang_code: String) -> void:
	_apply_localized_texts()


func _apply_localized_texts() -> void:
	if _header_label != null:
		_header_label.text = LocalizationManager.t("controls.header")
	if _hint_label != null:
		_hint_label.text = LocalizationManager.t("controls.hint")
	if _restore_btn != null:
		_restore_btn.text = LocalizationManager.t("common.restore_default")
	if _status_label != null and _capturing_action == &"":
		_status_label.text = LocalizationManager.t("controls.status_ready")
	for entry: Dictionary in SETTINGS_SCRIPT.REMAPPABLE_ACTIONS:
		var action_name: StringName = entry["action"]
		var lbl: Label = _action_labels.get(action_name, null) as Label
		if lbl != null:
			var label_key: String = str(entry.get("label_key", ""))
			lbl.text = LocalizationManager.t(label_key, {}, String(action_name))
	refresh_bindings()


func get_button_for_action(action_name: StringName) -> Button:
	return _action_buttons.get(action_name, null) as Button


func _on_restore_pressed() -> void:
	_capturing_action = &""
	if _settings != null:
		_settings.restore_default_controls()
	refresh_bindings()
	if _status_label != null:
		_status_label.text = LocalizationManager.t("controls.status_restored")
