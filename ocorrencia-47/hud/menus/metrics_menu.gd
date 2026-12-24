class_name MetricsMenu
extends VBoxContainer
## Menu 4 (Escolhas): seleção das métricas de velocidade e profundidade exibidas nos painéis do barco.

var _settings: GameSettings = null
var _header_label: Label = null
var _hint_label: Label = null
var _speed_label: Label = null
var _speed_option: OptionButton = null
var _depth_label: Label = null
var _depth_option: OptionButton = null
var _preview_label: Label = null
var _restore_btn: Button = null
var _syncing: bool = false


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 14)
	_build_ui()
	LocalizationManager.connect_language_changed(_on_language_changed)
	NavigationMetrics.connect_metrics_changed(_on_metrics_changed)
	_apply_localized_texts()


func _exit_tree() -> void:
	LocalizationManager.disconnect_language_changed(_on_language_changed)
	NavigationMetrics.disconnect_metrics_changed(_on_metrics_changed)


func bind_settings(settings: GameSettings) -> void:
	_settings = settings
	sync_from_settings()


func _build_ui() -> void:
	_header_label = Label.new()
	_header_label.text = LocalizationManager.t("metrics.header")
	_header_label.add_theme_font_size_override("font_size", 16)
	_header_label.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	add_child(_header_label)

	_hint_label = Label.new()
	_hint_label.text = LocalizationManager.t("metrics.hint")
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_font_size_override("font_size", 12)
	_hint_label.add_theme_color_override("font_color", Color(0.64, 0.74, 0.82, 0.92))
	add_child(_hint_label)

	var speed_row := HBoxContainer.new()
	speed_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speed_row.add_theme_constant_override("separation", 12)
	add_child(speed_row)

	_speed_label = Label.new()
	_speed_label.text = LocalizationManager.t("metrics.speed_label")
	_speed_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_speed_label.add_theme_font_size_override("font_size", 14)
	_speed_label.add_theme_color_override("font_color", Color(0.86, 0.90, 0.94, 1.0))
	speed_row.add_child(_speed_label)

	_speed_option = OptionButton.new()
	_speed_option.name = "SpeedMetricOptionButton"
	_speed_option.custom_minimum_size = Vector2(260, 34)
	_speed_option.focus_mode = Control.FOCUS_NONE
	_speed_option.item_selected.connect(_on_speed_selected)
	speed_row.add_child(_speed_option)

	var depth_row := HBoxContainer.new()
	depth_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	depth_row.add_theme_constant_override("separation", 12)
	add_child(depth_row)

	_depth_label = Label.new()
	_depth_label.text = LocalizationManager.t("metrics.depth_label")
	_depth_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_depth_label.add_theme_font_size_override("font_size", 14)
	_depth_label.add_theme_color_override("font_color", Color(0.86, 0.90, 0.94, 1.0))
	depth_row.add_child(_depth_label)

	_depth_option = OptionButton.new()
	_depth_option.name = "DepthMetricOptionButton"
	_depth_option.custom_minimum_size = Vector2(260, 34)
	_depth_option.focus_mode = Control.FOCUS_NONE
	_depth_option.item_selected.connect(_on_depth_selected)
	depth_row.add_child(_depth_option)

	_preview_label = Label.new()
	_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_label.add_theme_font_size_override("font_size", 13)
	_preview_label.add_theme_color_override("font_color", Color(0.60, 0.86, 0.95, 0.95))
	add_child(_preview_label)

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
	_syncing = true
	_populate_option_button(
		_speed_option,
		NavigationMetrics.get_available_speed_metrics(),
		_settings.get_speed_metric() if _settings != null else NavigationMetrics.get_speed_metric_id()
	)
	_populate_option_button(
		_depth_option,
		NavigationMetrics.get_available_depth_metrics(),
		_settings.get_depth_metric() if _settings != null else NavigationMetrics.get_depth_metric_id()
	)
	_update_preview()
	_syncing = false


func _populate_option_button(option: OptionButton, entries: Array[Dictionary], active_id: String) -> void:
	if option == null:
		return
	option.clear()
	var selected_idx: int = 0
	for i: int in range(entries.size()):
		var entry: Dictionary = entries[i]
		var metric_id: String = str(entry.get("id", ""))
		var label_text: String = str(entry.get("label", metric_id))
		option.add_item(label_text, i)
		option.set_item_metadata(i, metric_id)
		if metric_id == active_id:
			selected_idx = i
	if option.item_count > 0:
		option.select(selected_idx)


func _update_preview() -> void:
	if _preview_label == null:
		return
	_preview_label.text = LocalizationManager.t("metrics.preview", {
		"speed": NavigationMetrics.format_speed_from_mps(10.0),
		"depth": NavigationMetrics.format_depth_from_meters(12.4),
	})


func _on_language_changed(_lang_code: String) -> void:
	_apply_localized_texts()


func _on_metrics_changed(_speed_metric_id: String, _depth_metric_id: String) -> void:
	if _syncing:
		return
	sync_from_settings()


func _apply_localized_texts() -> void:
	if _header_label != null:
		_header_label.text = LocalizationManager.t("metrics.header")
	if _hint_label != null:
		_hint_label.text = LocalizationManager.t("metrics.hint")
	if _speed_label != null:
		_speed_label.text = LocalizationManager.t("metrics.speed_label")
	if _depth_label != null:
		_depth_label.text = LocalizationManager.t("metrics.depth_label")
	if _restore_btn != null:
		_restore_btn.text = LocalizationManager.t("common.restore_default")
	sync_from_settings()


func _on_speed_selected(index: int) -> void:
	if _syncing or _speed_option == null or index < 0 or index >= _speed_option.item_count:
		return
	var metric_id: String = str(_speed_option.get_item_metadata(index))
	if _settings != null:
		_settings.set_speed_metric(metric_id, true)
	else:
		NavigationMetrics.set_speed_metric(metric_id)
	_update_preview()


func _on_depth_selected(index: int) -> void:
	if _syncing or _depth_option == null or index < 0 or index >= _depth_option.item_count:
		return
	var metric_id: String = str(_depth_option.get_item_metadata(index))
	if _settings != null:
		_settings.set_depth_metric(metric_id, true)
	else:
		NavigationMetrics.set_depth_metric(metric_id)
	_update_preview()


func _on_restore_pressed() -> void:
	if _settings != null:
		_settings.restore_default_metrics()
	else:
		NavigationMetrics.restore_defaults()
	sync_from_settings()


func get_speed_option() -> OptionButton:
	return _speed_option


func get_depth_option() -> OptionButton:
	return _depth_option
