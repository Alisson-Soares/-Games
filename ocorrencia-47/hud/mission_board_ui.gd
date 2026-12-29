class_name MissionBoardUI
extends Control
## Interface modal sóbria do Quadro de Missões do cais (compatível com AgX).

signal modal_closed(reason: StringName)
signal mission_selected(mission_id: StringName)

var _player: Player = null
var _objectives: ObjectivesManager = null
var _is_open: bool = false
var _saved_input_blocked: bool = false

var _title_label: Label = null
var _subtitle_label: Label = null
var _list_container: VBoxContainer = null
var _status_label: Label = null
var _close_btn: Button = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build_ui()
	_set_tree_mouse_filter(self, Control.MOUSE_FILTER_IGNORE)
	LocalizationManager.connect_language_changed(_on_language_changed)


func _exit_tree() -> void:
	LocalizationManager.disconnect_language_changed(_on_language_changed)


func bind_systems(target_player: Player, target_objectives: ObjectivesManager) -> void:
	if _objectives != null and is_instance_valid(_objectives):
		if _objectives.mission_board_updated.is_connected(_on_board_updated):
			_objectives.mission_board_updated.disconnect(_on_board_updated)
	_player = target_player
	_objectives = target_objectives
	if _objectives != null and not _objectives.mission_board_updated.is_connected(_on_board_updated):
		_objectives.mission_board_updated.connect(_on_board_updated)
	if _is_open:
		refresh_ui()


func is_open() -> bool:
	return _is_open


func open_modal() -> void:
	if _is_open:
		return
	_is_open = true
	_saved_input_blocked = _player.input_blocked if _player != null else false
	if _player != null:
		_player.set_input_blocked(true)
	if not DisplayServer.get_name().to_lower().contains("headless"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_tree_mouse_filter(self, Control.MOUSE_FILTER_STOP)
	visible = true
	if _status_label != null:
		_status_label.text = ""
	refresh_ui()


func close_modal(reason: StringName = &"closed", restore_input: bool = true) -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	_set_tree_mouse_filter(self, Control.MOUSE_FILTER_IGNORE)
	if restore_input:
		if _player != null and is_instance_valid(_player):
			_player.set_input_blocked(_saved_input_blocked)
		if not DisplayServer.get_name().to_lower().contains("headless") and not _saved_input_blocked:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	modal_closed.emit(reason)


func _on_board_updated() -> void:
	if _is_open:
		refresh_ui()


func _on_language_changed(_lang_code: String) -> void:
	if _title_label != null:
		_title_label.text = LocalizationManager.t("missions.board.title")
	if _subtitle_label != null:
		_subtitle_label.text = LocalizationManager.t("missions.board.subtitle")
	if _close_btn != null:
		_close_btn.text = LocalizationManager.t("common.back")
	if _is_open:
		refresh_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "BoardBackdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.032, 0.045, 0.58)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.name = "BoardPanel"
	panel.custom_minimum_size = Vector2(600.0, 440.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.058, 0.072, 0.94)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.30, 0.36, 0.40, 0.85)
	style.corner_radius_top_left = 5
	style.corner_radius_top_right = 5
	style.corner_radius_bottom_right = 5
	style.corner_radius_bottom_left = 5
	panel.add_theme_stylebox_override(&"panel", style)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override(&"margin_left", 20)
	margin.add_theme_constant_override(&"margin_right", 20)
	margin.add_theme_constant_override(&"margin_top", 18)
	margin.add_theme_constant_override(&"margin_bottom", 18)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 10)
	margin.add_child(vbox)

	_title_label = Label.new()
	_title_label.text = LocalizationManager.t("missions.board.title")
	_title_label.add_theme_font_size_override(&"font_size", 18)
	_title_label.add_theme_color_override(&"font_color", Color(0.84, 0.88, 0.91, 1.0))
	vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.text = LocalizationManager.t("missions.board.subtitle")
	_subtitle_label.add_theme_font_size_override(&"font_size", 12)
	_subtitle_label.add_theme_color_override(&"font_color", Color(0.64, 0.72, 0.77, 0.92))
	vbox.add_child(_subtitle_label)

	vbox.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_list_container = VBoxContainer.new()
	_list_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_container.add_theme_constant_override(&"separation", 8)
	scroll.add_child(_list_container)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override(&"font_size", 12)
	_status_label.add_theme_color_override(&"font_color", Color(0.72, 0.82, 0.86, 0.95))
	vbox.add_child(_status_label)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(footer)

	_close_btn = Button.new()
	_close_btn.name = "BoardCloseButton"
	_close_btn.text = LocalizationManager.t("common.back")
	_close_btn.custom_minimum_size = Vector2(110.0, 34.0)
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.pressed.connect(close_modal.bind(&"button"))
	footer.add_child(_close_btn)


func refresh_ui() -> void:
	if _list_container == null or _objectives == null:
		return

	for child: Node in _list_container.get_children():
		_list_container.remove_child(child)
		child.queue_free()

	var missions: Array[MissionData] = _objectives.get_visible_board_missions()
	for mission: MissionData in missions:
		if mission == null:
			continue
		var is_completed: bool = _objectives.is_mission_completed(mission.mission_id)
		var is_active: bool = _objectives.active_mission != null and _objectives.active_mission.mission_id == mission.mission_id

		var card := PanelContainer.new()
		var c_style := StyleBoxFlat.new()
		c_style.bg_color = Color(0.068, 0.086, 0.104, 0.88)
		c_style.border_width_left = 1
		c_style.border_width_top = 1
		c_style.border_width_right = 1
		c_style.border_width_bottom = 1
		c_style.border_color = Color(0.38, 0.56, 0.52, 0.85) if is_active else Color(0.22, 0.29, 0.34, 0.72)
		card.add_theme_stylebox_override(&"panel", c_style)
		_list_container.add_child(card)

		var cm := MarginContainer.new()
		cm.add_theme_constant_override(&"margin_left", 12)
		cm.add_theme_constant_override(&"margin_right", 12)
		cm.add_theme_constant_override(&"margin_top", 10)
		cm.add_theme_constant_override(&"margin_bottom", 10)
		card.add_child(cm)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override(&"separation", 12)
		cm.add_child(hbox)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override(&"separation", 3)
		hbox.add_child(info)

		var title_lbl := Label.new()
		title_lbl.text = "[%s] %s" % [mission.get_category_label(), mission.get_title()]
		title_lbl.add_theme_font_size_override(&"font_size", 14)
		title_lbl.add_theme_color_override(&"font_color", Color(0.84, 0.88, 0.91, 1.0))
		info.add_child(title_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = mission.get_description()
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override(&"font_size", 11)
		desc_lbl.add_theme_color_override(&"font_color", Color(0.68, 0.75, 0.80, 0.92))
		info.add_child(desc_lbl)

		var area_hint: String = _objectives.get_mission_area_hint_for_board(mission)
		var meta_lbl := Label.new()
		meta_lbl.text = LocalizationManager.t("missions.board.meta_line", {
			"area": area_hint,
			"min": mission.reward_minimum,
			"max": mission.reward_bonus,
		})
		meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		meta_lbl.add_theme_font_size_override(&"font_size", 11)
		meta_lbl.add_theme_color_override(&"font_color", Color(0.74, 0.78, 0.64, 0.92))
		info.add_child(meta_lbl)

		var btn := Button.new()
		btn.name = "AcceptBtn_%s" % String(mission.mission_id)
		btn.custom_minimum_size = Vector2(148.0, 38.0)
		btn.focus_mode = Control.FOCUS_NONE
		if is_completed:
			btn.text = LocalizationManager.t("missions.board.completed")
			btn.disabled = true
		elif is_active:
			btn.text = LocalizationManager.t("missions.board.active")
			btn.disabled = true
		else:
			btn.text = LocalizationManager.t("missions.board.accept")
			btn.pressed.connect(accept_mission_by_ref.bind(mission))
		hbox.add_child(btn)


func accept_mission_by_ref(mission: MissionData) -> bool:
	if _objectives == null or mission == null:
		return false
	var ok: bool = _objectives.accept_mission(mission)
	if ok:
		mission_selected.emit(mission.mission_id)
		if _status_label != null:
			_status_label.text = LocalizationManager.t("missions.board.accepted_msg", {"title": mission.get_title()})
	refresh_ui()
	return ok


func _set_tree_mouse_filter(node: Node, mode: Control.MouseFilter) -> void:
	if node is Control:
		(node as Control).mouse_filter = mode
	for child: Node in node.get_children():
		_set_tree_mouse_filter(child, mode)
