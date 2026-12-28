class_name HotbarUI
extends VBoxContainer
## Interface da hotbar em 4 bóias separadas, com feedback de requisitos, cooldowns e reorganização.

const SLOT_SCRIPT := preload("res://hud/hotbar/hotbar_slot_ui.gd")

var _controller: PlayerItemController = null
var _hotbar_data: HotbarData = null

var _slots: Array[HotbarSlotUI] = []
var _name_labels: Array[Label] = []
var _feedback_label: Label = null
var _effects_label: Label = null
var _buoys_row: HBoxContainer = null
var _hint_label: Label = null

var _feedback_timer: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_END
	add_theme_constant_override(&"separation", 4)
	_build_ui()
	LocalizationManager.connect_language_changed(_on_language_changed)


func _exit_tree() -> void:
	LocalizationManager.disconnect_language_changed(_on_language_changed)


func _on_language_changed(_lang_code: String) -> void:
	_refresh_all_slots()
	_sync_controller_state()
	_update_effects_label()


func _build_ui() -> void:
	_feedback_label = Label.new()
	_feedback_label.name = "HotbarFeedbackLabel"
	_feedback_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_label.add_theme_font_size_override(&"font_size", 13)
	_feedback_label.add_theme_color_override(&"font_outline_color", Color(0.02, 0.04, 0.06, 0.92))
	_feedback_label.add_theme_constant_override(&"outline_size", 3)
	_feedback_label.visible = false
	add_child(_feedback_label)

	_effects_label = Label.new()
	_effects_label.name = "HotbarEffectsLabel"
	_effects_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_effects_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_effects_label.add_theme_font_size_override(&"font_size", 11)
	_effects_label.add_theme_color_override(&"font_color", Color(0.64, 0.80, 0.84, 0.90))
	_effects_label.add_theme_color_override(&"font_outline_color", Color(0.02, 0.04, 0.06, 0.90))
	_effects_label.add_theme_constant_override(&"outline_size", 2)
	_effects_label.visible = false
	add_child(_effects_label)

	_buoys_row = HBoxContainer.new()
	_buoys_row.name = "BuoysRow"
	_buoys_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_buoys_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_buoys_row.add_theme_constant_override(&"separation", 18)
	add_child(_buoys_row)

	for i: int in range(HotbarData.SLOT_COUNT):
		var col := VBoxContainer.new()
		col.name = "BuoyColumn_%d" % i
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override(&"separation", 2)
		_buoys_row.add_child(col)

		var slot_ui: HotbarSlotUI = SLOT_SCRIPT.new(i) as HotbarSlotUI
		slot_ui.name = "BuoySlot_%d" % i
		slot_ui.slot_swap_requested.connect(_on_slot_swap_requested)
		slot_ui.slot_reorder_clicked.connect(_on_slot_reorder_clicked)
		slot_ui.slot_press_started.connect(_on_slot_press_started)
		slot_ui.slot_press_ended.connect(_on_slot_press_ended)
		col.add_child(slot_ui)
		_slots.append(slot_ui)

		var name_lbl := Label.new()
		name_lbl.name = "SlotName_%d" % i
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override(&"font_size", 11)
		name_lbl.add_theme_color_override(&"font_color", Color(0.80, 0.85, 0.89, 1.0))
		name_lbl.modulate = Color(1.0, 1.0, 1.0, 0.66)
		name_lbl.add_theme_color_override(&"font_outline_color", Color(0.02, 0.04, 0.06, 0.92))
		name_lbl.add_theme_constant_override(&"outline_size", 2)
		name_lbl.text = LocalizationManager.t("hotbar.empty_slot")
		col.add_child(name_lbl)
		_name_labels.append(name_lbl)

	_hint_label = Label.new()
	_hint_label.name = "HotbarHintLabel"
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override(&"font_size", 11)
	_hint_label.add_theme_color_override(&"font_color", Color(0.72, 0.78, 0.83, 0.64))
	_hint_label.add_theme_color_override(&"font_outline_color", Color(0.02, 0.04, 0.06, 0.90))
	_hint_label.add_theme_constant_override(&"outline_size", 2)
	_hint_label.text = LocalizationManager.t("hotbar.hint_normal")
	add_child(_hint_label)


func get_slot_ui(index: int) -> HotbarSlotUI:
	if index < 0 or index >= _slots.size():
		return null
	return _slots[index]


func bind_item_controller(controller: PlayerItemController) -> void:
	_disconnect_controller_signals()
	_controller = controller
	_hotbar_data = controller.hotbar if controller != null else null

	if _controller != null:
		if not _controller.hotbar_disabled_changed.is_connected(_on_hotbar_disabled_changed):
			_controller.hotbar_disabled_changed.connect(_on_hotbar_disabled_changed)
		if not _controller.reorder_mode_changed.is_connected(_on_reorder_mode_changed):
			_controller.reorder_mode_changed.connect(_on_reorder_mode_changed)
		if not _controller.swap_source_changed.is_connected(_on_swap_source_changed):
			_controller.swap_source_changed.connect(_on_swap_source_changed)
		if not _controller.hold_progress_changed.is_connected(_on_hold_progress_changed):
			_controller.hold_progress_changed.connect(_on_hold_progress_changed)
		if not _controller.feedback_emitted.is_connected(_on_feedback_emitted):
			_controller.feedback_emitted.connect(_on_feedback_emitted)
		if not _controller.slot_error_flash.is_connected(_on_slot_error_flash):
			_controller.slot_error_flash.connect(_on_slot_error_flash)

	if _hotbar_data != null and not _hotbar_data.slots_changed.is_connected(_refresh_all_slots):
		_hotbar_data.slots_changed.connect(_refresh_all_slots)

	_refresh_all_slots()
	_sync_controller_state()


func _disconnect_controller_signals() -> void:
	if _hotbar_data != null and _hotbar_data.slots_changed.is_connected(_refresh_all_slots):
		_hotbar_data.slots_changed.disconnect(_refresh_all_slots)
	if _controller == null:
		return
	if _controller.hotbar_disabled_changed.is_connected(_on_hotbar_disabled_changed):
		_controller.hotbar_disabled_changed.disconnect(_on_hotbar_disabled_changed)
	if _controller.reorder_mode_changed.is_connected(_on_reorder_mode_changed):
		_controller.reorder_mode_changed.disconnect(_on_reorder_mode_changed)
	if _controller.swap_source_changed.is_connected(_on_swap_source_changed):
		_controller.swap_source_changed.disconnect(_on_swap_source_changed)
	if _controller.hold_progress_changed.is_connected(_on_hold_progress_changed):
		_controller.hold_progress_changed.disconnect(_on_hold_progress_changed)
	if _controller.feedback_emitted.is_connected(_on_feedback_emitted):
		_controller.feedback_emitted.disconnect(_on_feedback_emitted)
	if _controller.slot_error_flash.is_connected(_on_slot_error_flash):
		_controller.slot_error_flash.disconnect(_on_slot_error_flash)


func _refresh_all_slots() -> void:
	if _hotbar_data == null:
		return
	for i: int in range(_slots.size()):
		var item: ItemBase = _hotbar_data.get_slot(i)
		_slots[i].set_item(item)
		_name_labels[i].text = item.get_short_label() if item != null else LocalizationManager.t("hotbar.empty_slot")


func _sync_controller_state() -> void:
	if _controller == null:
		return
	var disabled: bool = _controller.is_hotbar_disabled()
	var reorder: bool = _controller.is_reorder_mode()
	var swap_src: int = _controller.get_swap_source_index()
	for i: int in range(_slots.size()):
		_slots[i].set_hotbar_disabled(disabled)
		_slots[i].set_reorder_mode(reorder)
		_slots[i].set_swap_source(i == swap_src)
	_update_hint_label(disabled, reorder)


func _process(delta: float) -> void:
	if _feedback_timer > 0.0:
		_feedback_timer = maxf(_feedback_timer - delta, 0.0)
		if _feedback_timer <= 0.0 and _feedback_label != null:
			_feedback_label.visible = false

	if _controller == null:
		return

	var ctx: ItemUseContext = _controller.get_use_context()
	var disabled: bool = _controller.is_hotbar_disabled()
	for i: int in range(_slots.size()):
		var item: ItemBase = _slots[i].get_item()
		if item != null:
			_slots[i].set_requirements_ok(item.can_use(ctx))
		else:
			_slots[i].set_requirements_ok(true)
		if i < _name_labels.size():
			var lbl_alpha: float = 0.45 if disabled else (0.95 if _slots[i].is_visually_active() else 0.66)
			_name_labels[i].modulate = Color(1.0, 1.0, 1.0, lbl_alpha)

	_update_effects_label()


func _update_effects_label() -> void:
	if _effects_label == null or _controller == null:
		return
	var summary: Dictionary = _controller.get_active_effects_summary()
	var parts: PackedStringArray = PackedStringArray()

	var calm_pts: float = float(summary.get("calmative_remaining_points", 0.0))
	var calm_time: float = float(summary.get("calmative_time_left", 0.0))
	if calm_pts > 0.05:
		parts.append(LocalizationManager.t("hotbar.effects.calmative", {
			"points": "%.0f" % calm_pts,
			"time": ItemBase.format_time(calm_time),
		}))

	var speed_left: float = float(summary.get("caffeine_speed_left", 0.0))
	if speed_left > 0.05:
		parts.append(LocalizationManager.t("hotbar.effects.caffeine_speed", {
			"time": ItemBase.format_time(speed_left),
		}))

	var vision_left: float = float(summary.get("caffeine_vision_penalty_left", 0.0))
	if vision_left > 0.05:
		parts.append(LocalizationManager.t("hotbar.effects.vision_penalty", {
			"time": ItemBase.format_time(vision_left),
		}))

	if parts.is_empty():
		_effects_label.visible = false
	else:
		_effects_label.text = " | ".join(parts)
		_effects_label.visible = true


func _update_hint_label(disabled: bool, reorder: bool) -> void:
	if _hint_label == null:
		return
	if disabled:
		_hint_label.text = LocalizationManager.t("hotbar.hint_disabled")
		_hint_label.add_theme_color_override(&"font_color", Color(0.62, 0.67, 0.72, 0.54))
	elif reorder:
		_hint_label.text = LocalizationManager.t("hotbar.hint_reorder")
		_hint_label.add_theme_color_override(&"font_color", Color(0.56, 0.78, 0.84, 0.94))
	else:
		_hint_label.text = LocalizationManager.t("hotbar.hint_normal")
		_hint_label.add_theme_color_override(&"font_color", Color(0.72, 0.78, 0.83, 0.64))


func _on_hotbar_disabled_changed(disabled: bool) -> void:
	for slot_ui: HotbarSlotUI in _slots:
		slot_ui.set_hotbar_disabled(disabled)
	var reorder: bool = _controller != null and _controller.is_reorder_mode()
	_update_hint_label(disabled, reorder)


func _on_reorder_mode_changed(enabled: bool) -> void:
	for slot_ui: HotbarSlotUI in _slots:
		slot_ui.set_reorder_mode(enabled)
	var disabled: bool = _controller != null and _controller.is_hotbar_disabled()
	_update_hint_label(disabled, enabled)


func _on_swap_source_changed(slot_index: int) -> void:
	for i: int in range(_slots.size()):
		_slots[i].set_swap_source(i == slot_index)


func _on_hold_progress_changed(slot_index: int, progress: float) -> void:
	if slot_index >= 0 and slot_index < _slots.size():
		_slots[slot_index].set_hold_progress(progress)


func _on_slot_error_flash(slot_index: int) -> void:
	if slot_index >= 0 and slot_index < _slots.size():
		_slots[slot_index].trigger_error_flash()


func _on_feedback_emitted(message: String, is_error: bool) -> void:
	if _feedback_label == null:
		return
	_feedback_label.text = message
	_feedback_label.add_theme_color_override(
		&"font_color",
		Color(0.98, 0.48, 0.44, 1.0) if is_error else Color(0.78, 0.94, 0.98, 1.0)
	)
	_feedback_label.visible = message != ""
	_feedback_timer = 2.8 if message != "" else 0.0


func _on_slot_swap_requested(from_index: int, to_index: int) -> void:
	if _controller != null:
		_controller.swap_hotbar_slots(from_index, to_index)


func _on_slot_reorder_clicked(slot_index: int) -> void:
	if _controller != null:
		_controller.select_or_swap_slot_in_reorder(slot_index)


func _on_slot_press_started(slot_index: int) -> void:
	if _controller != null:
		_controller.begin_slot_press(slot_index, &"mouse")


func _on_slot_press_ended(slot_index: int) -> void:
	if _controller != null:
		_controller.end_slot_press(slot_index, &"mouse")
