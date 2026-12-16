class_name VideoMenu
extends VBoxContainer
## Menu 2 (Escolhas): configuração responsiva de Tela Cheia / Janela e Claridade do jogo.

const SETTINGS_SCRIPT := preload("res://core/game_settings.gd")

var _settings: GameSettings = null
var _header_label: Label = null
var _fullscreen_label: Label = null
var _fullscreen_check: CheckButton = null
var _brightness_label: Label = null
var _brightness_slider: HSlider = null
var _brightness_value_label: Label = null
var _note_label: Label = null
var _restore_btn: Button = null
var _syncing: bool = false


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 14)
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
	_header_label.text = LocalizationManager.t("video.header")
	_header_label.add_theme_font_size_override("font_size", 16)
	_header_label.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	add_child(_header_label)

	var fs_row := HBoxContainer.new()
	fs_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fs_row.add_theme_constant_override("separation", 12)
	add_child(fs_row)

	_fullscreen_label = Label.new()
	_fullscreen_label.text = LocalizationManager.t("video.fullscreen_label")
	_fullscreen_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fullscreen_label.add_theme_font_size_override("font_size", 14)
	_fullscreen_label.add_theme_color_override("font_color", Color(0.86, 0.90, 0.94, 1.0))
	fs_row.add_child(_fullscreen_label)

	_fullscreen_check = CheckButton.new()
	_fullscreen_check.text = LocalizationManager.t("video.fullscreen_enabled_default")
	_fullscreen_check.focus_mode = Control.FOCUS_NONE
	_fullscreen_check.toggled.connect(_on_fullscreen_toggled)
	fs_row.add_child(_fullscreen_check)

	var bright_row := HBoxContainer.new()
	bright_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bright_row.add_theme_constant_override("separation", 12)
	add_child(bright_row)

	_brightness_label = Label.new()
	_brightness_label.text = LocalizationManager.t("video.brightness_label")
	_brightness_label.custom_minimum_size = Vector2(150, 0)
	_brightness_label.add_theme_font_size_override("font_size", 14)
	_brightness_label.add_theme_color_override("font_color", Color(0.86, 0.90, 0.94, 1.0))
	bright_row.add_child(_brightness_label)

	_brightness_slider = HSlider.new()
	_brightness_slider.min_value = SETTINGS_SCRIPT.MIN_BRIGHTNESS
	_brightness_slider.max_value = SETTINGS_SCRIPT.MAX_BRIGHTNESS
	_brightness_slider.step = 0.05
	_brightness_slider.value = SETTINGS_SCRIPT.DEFAULT_BRIGHTNESS
	_brightness_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brightness_slider.focus_mode = Control.FOCUS_NONE
	_brightness_slider.value_changed.connect(_on_brightness_changed)
	bright_row.add_child(_brightness_slider)

	_brightness_value_label = Label.new()
	_brightness_value_label.text = "100%"
	_brightness_value_label.custom_minimum_size = Vector2(56, 0)
	_brightness_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_brightness_value_label.add_theme_font_size_override("font_size", 14)
	_brightness_value_label.add_theme_color_override("font_color", Color(0.75, 0.85, 0.93, 1.0))
	bright_row.add_child(_brightness_value_label)

	_note_label = Label.new()
	_note_label.text = LocalizationManager.t("video.note")
	_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note_label.add_theme_font_size_override("font_size", 12)
	_note_label.add_theme_color_override("font_color", Color(0.64, 0.74, 0.82, 0.92))
	add_child(_note_label)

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


func sync_from_settings() -> void:
	if _settings == null:
		return
	_syncing = true
	if _fullscreen_check != null:
		_fullscreen_check.button_pressed = _settings.fullscreen_enabled
		_fullscreen_check.text = LocalizationManager.t("video.fullscreen_on" if _settings.fullscreen_enabled else "video.fullscreen_off")
	if _brightness_slider != null:
		_brightness_slider.value = _settings.brightness
	_update_brightness_label(_settings.brightness)
	_syncing = false


func _on_language_changed(_lang_code: String) -> void:
	_apply_localized_texts()


func _apply_localized_texts() -> void:
	if _header_label != null:
		_header_label.text = LocalizationManager.t("video.header")
	if _fullscreen_label != null:
		_fullscreen_label.text = LocalizationManager.t("video.fullscreen_label")
	if _brightness_label != null:
		_brightness_label.text = LocalizationManager.t("video.brightness_label")
	if _note_label != null:
		_note_label.text = LocalizationManager.t("video.note")
	if _restore_btn != null:
		_restore_btn.text = LocalizationManager.t("common.restore_default")
	if _fullscreen_check != null:
		if _settings != null:
			_fullscreen_check.text = LocalizationManager.t("video.fullscreen_on" if _settings.fullscreen_enabled else "video.fullscreen_off")
		else:
			_fullscreen_check.text = LocalizationManager.t("video.fullscreen_on" if _fullscreen_check.button_pressed else "video.fullscreen_off")


func get_fullscreen_toggle() -> CheckButton:
	return _fullscreen_check


func get_brightness_slider() -> HSlider:
	return _brightness_slider


func _update_brightness_label(val: float) -> void:
	if _brightness_value_label != null:
		_brightness_value_label.text = "%d%%" % int(round(val * 100.0))


func _on_fullscreen_toggled(enabled: bool) -> void:
	if _fullscreen_check != null:
		_fullscreen_check.text = LocalizationManager.t("video.fullscreen_on" if enabled else "video.fullscreen_off")
	if _syncing or _settings == null:
		return
	_settings.set_fullscreen(enabled)


func _on_brightness_changed(value: float) -> void:
	_update_brightness_label(value)
	if _syncing or _settings == null:
		return
	_settings.set_brightness(value)


func _on_restore_pressed() -> void:
	if _settings != null:
		_settings.restore_default_video()
	sync_from_settings()
