class_name AudioMenu
extends VBoxContainer
## Menu 3 (Escolhas): controles responsivos de volume respeitando a hierarquia sonora de alma.md.

const BUS_DEFINITIONS: Array[Dictionary] = [
	{"bus": "Master", "label_key": "audio.buses.Master"},
	{"bus": "Ambient", "label_key": "audio.buses.Ambient"},
	{"bus": "SFX", "label_key": "audio.buses.SFX"},
	{"bus": "Voices", "label_key": "audio.buses.Voices"},
]

var _settings: GameSettings = null
var _header_label: Label = null
var _hint_label: Label = null
var _bus_labels: Dictionary = {}
var _sliders: Dictionary = {}
var _value_labels: Dictionary = {}
var _restore_btn: Button = null
var _syncing: bool = false


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)
	_build_ui()
	LocalizationManager.connect_language_changed(_on_language_changed)
	_apply_localized_texts()


func _exit_tree() -> void:
	LocalizationManager.disconnect_language_changed(_on_language_changed)


func bind_settings(settings: GameSettings) -> void:
	_settings = settings
	sync_from_settings()


func _build_ui() -> void:
	_header_label = Label.new()
	_header_label.text = LocalizationManager.t("audio.header")
	_header_label.add_theme_font_size_override("font_size", 16)
	_header_label.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	add_child(_header_label)

	_hint_label = Label.new()
	_hint_label.text = LocalizationManager.t("audio.hint")
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_font_size_override("font_size", 12)
	_hint_label.add_theme_color_override("font_color", Color(0.64, 0.74, 0.82, 0.92))
	add_child(_hint_label)

	for entry: Dictionary in BUS_DEFINITIONS:
		var bus_name: String = String(entry["bus"])
		var label_key: String = str(entry.get("label_key", ""))
		var label_text: String = LocalizationManager.t(label_key, {}, bus_name)

		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 12)
		add_child(row)

		var lbl := Label.new()
		lbl.text = label_text
		lbl.custom_minimum_size = Vector2(150, 0)
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", Color(0.86, 0.90, 0.94, 1.0))
		row.add_child(lbl)
		_bus_labels[bus_name] = lbl

		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.01
		slider.value = 1.0
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.focus_mode = Control.FOCUS_NONE
		slider.value_changed.connect(_on_slider_changed.bind(bus_name))
		row.add_child(slider)
		_sliders[bus_name] = slider

		var val_lbl := Label.new()
		val_lbl.text = "100%"
		val_lbl.custom_minimum_size = Vector2(56, 0)
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_lbl.add_theme_font_size_override("font_size", 14)
		val_lbl.add_theme_color_override("font_color", Color(0.75, 0.85, 0.93, 1.0))
		row.add_child(val_lbl)
		_value_labels[bus_name] = val_lbl

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(spacer)

	var footer := HBoxContainer.new()
	footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.alignment = BoxContainer.ALIGNMENT_END
	add_child(footer)

	_restore_btn = Button.new()
	_restore_btn.text = LocalizationManager.t("common.restore_default")
	_restore_btn.custom_minimum_size = Vector2(150, 34)
	_restore_btn.focus_mode = Control.FOCUS_NONE
	_restore_btn.pressed.connect(_on_restore_pressed)
	footer.add_child(_restore_btn)


func _on_language_changed(_lang_code: String) -> void:
	_apply_localized_texts()


func _apply_localized_texts() -> void:
	if _header_label != null:
		_header_label.text = LocalizationManager.t("audio.header")
	if _hint_label != null:
		_hint_label.text = LocalizationManager.t("audio.hint")
	if _restore_btn != null:
		_restore_btn.text = LocalizationManager.t("common.restore_default")
	for entry: Dictionary in BUS_DEFINITIONS:
		var bus_name: String = String(entry["bus"])
		var lbl: Label = _bus_labels.get(bus_name, null) as Label
		if lbl != null:
			lbl.text = LocalizationManager.t(str(entry.get("label_key", "")), {}, bus_name)
	sync_from_settings()


func sync_from_settings() -> void:
	if _settings == null:
		return
	_syncing = true
	for entry: Dictionary in BUS_DEFINITIONS:
		var bus_name: String = String(entry["bus"])
		var val: float = _settings.get_bus_volume(bus_name)
		var slider: HSlider = _sliders.get(bus_name, null) as HSlider
		if slider != null:
			slider.value = val
		_update_value_label(bus_name, val)
	_syncing = false


func get_slider_for_bus(bus_name: String) -> HSlider:
	return _sliders.get(bus_name, null) as HSlider


func _update_value_label(bus_name: String, val: float) -> void:
	var val_lbl: Label = _value_labels.get(bus_name, null) as Label
	if val_lbl == null:
		return
	if val <= 0.005:
		val_lbl.text = LocalizationManager.t("audio.muted")
	else:
		val_lbl.text = "%d%%" % int(round(val * 100.0))


func _on_slider_changed(value: float, bus_name: String) -> void:
	_update_value_label(bus_name, value)
	if _syncing or _settings == null:
		return
	_settings.set_bus_volume(bus_name, value)


func _on_restore_pressed() -> void:
	if _settings != null:
		_settings.restore_default_audio()
	sync_from_settings()
