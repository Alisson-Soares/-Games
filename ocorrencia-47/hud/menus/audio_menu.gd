class_name AudioMenu
extends VBoxContainer
## Menu 3 (Escolhas): controles responsivos de volume respeitando a hierarquia sonora de alma.md.

const BUS_DEFINITIONS: Array[Dictionary] = [
	{"bus": "Master", "label": "Volume Geral"},
	{"bus": "Ambient", "label": "Ambiente Marítimo"},
	{"bus": "SFX", "label": "Efeitos & Cabo"},
	{"bus": "Voices", "label": "Vozes / Rádio"},
]

var _settings: GameSettings = null
var _sliders: Dictionary = {}
var _value_labels: Dictionary = {}
var _restore_btn: Button = null
var _syncing: bool = false


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)
	_build_ui()


func bind_settings(settings: GameSettings) -> void:
	_settings = settings
	sync_from_settings()


func _build_ui() -> void:
	var header := Label.new()
	header.text = "SOM — CANAIS DE ÁUDIO"
	header.add_theme_font_size_override("font_size", 16)
	header.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	add_child(header)

	var hint := Label.new()
	hint.text = "Ajuste os canais mantendo vozes/rádio e efeitos de profundidade legíveis sobre o ambiente."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.64, 0.74, 0.82, 0.92))
	add_child(hint)

	for entry: Dictionary in BUS_DEFINITIONS:
		var bus_name: String = String(entry["bus"])
		var label_text: String = String(entry["label"])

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
	_restore_btn.text = "Restaurar Padrão"
	_restore_btn.custom_minimum_size = Vector2(150, 34)
	_restore_btn.focus_mode = Control.FOCUS_NONE
	_restore_btn.pressed.connect(_on_restore_pressed)
	footer.add_child(_restore_btn)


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
		val_lbl.text = "Mudo"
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
