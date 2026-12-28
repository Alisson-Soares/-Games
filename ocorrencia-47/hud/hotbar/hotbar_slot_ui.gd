class_name HotbarSlotUI
extends Control
## Slot individual em moldura de bóia salva-vidas, com item centralizado no vão e suporte a arrastar/soltar.

signal slot_swap_requested(from_index: int, to_index: int)
signal slot_reorder_clicked(slot_index: int)
signal slot_press_started(slot_index: int)
signal slot_press_ended(slot_index: int)

const BUOY_FRAME_PATH: String = "res://hud/hotbar/icone_moldura_boia.png"
const HUD_DESATURATE_SHADER: Shader = preload("res://hud/shaders/hud_desaturate.gdshader")
const SLOT_PIXEL_SIZE: float = 96.0
const HOLE_PIXEL_SIZE: float = 42.0
const OPACITY_INACTIVE_OCCUPIED: float = 0.70
const OPACITY_INACTIVE_EMPTY: float = 0.56
const OPACITY_ACTIVE: float = 0.98
const OPACITY_DISABLED: float = 0.36
const OPACITY_DEPLETED: float = 0.48
const OPACITY_UNMET: float = 0.58

var slot_index: int = 0

var _item: ItemBase = null
var _hotbar_disabled: bool = false
var _reorder_mode: bool = false
var _is_swap_source: bool = false
var _hold_progress: float = 0.0
var _error_flash_timer: float = 0.0
var _requirements_ok: bool = true
var _mouse_pressing: bool = false
var _drag_started: bool = false

var _hole_backdrop: Panel = null
var _buoy_frame: TextureRect = null
var _item_icon: TextureRect = null
var _placeholder_label: Label = null
var _cooldown_overlay: Panel = null
var _cooldown_label: Label = null
var _key_badge: Label = null
var _charges_badge: Label = null

static var _cached_buoy_texture: Texture2D = null


func _init(idx: int = 0) -> void:
	slot_index = idx
	custom_minimum_size = Vector2(SLOT_PIXEL_SIZE, SLOT_PIXEL_SIZE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()


func _build_ui() -> void:
	var half_hole: float = HOLE_PIXEL_SIZE * 0.5

	_hole_backdrop = Panel.new()
	_hole_backdrop.name = "HoleBackdrop"
	_hole_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hole_backdrop.anchor_left = 0.5
	_hole_backdrop.anchor_top = 0.5
	_hole_backdrop.anchor_right = 0.5
	_hole_backdrop.anchor_bottom = 0.5
	_hole_backdrop.offset_left = -half_hole
	_hole_backdrop.offset_top = -half_hole
	_hole_backdrop.offset_right = half_hole
	_hole_backdrop.offset_bottom = half_hole
	var hole_style := StyleBoxFlat.new()
	hole_style.bg_color = Color(0.035, 0.065, 0.095, 0.78)
	hole_style.corner_radius_top_left = 999
	hole_style.corner_radius_top_right = 999
	hole_style.corner_radius_bottom_right = 999
	hole_style.corner_radius_bottom_left = 999
	_hole_backdrop.add_theme_stylebox_override(&"panel", hole_style)
	add_child(_hole_backdrop)

	_item_icon = TextureRect.new()
	_item_icon.name = "ItemIcon"
	_item_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_item_icon.anchor_left = 0.5
	_item_icon.anchor_top = 0.5
	_item_icon.anchor_right = 0.5
	_item_icon.anchor_bottom = 0.5
	_item_icon.offset_left = -half_hole
	_item_icon.offset_top = -half_hole
	_item_icon.offset_right = half_hole
	_item_icon.offset_bottom = half_hole
	_item_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_item_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_item_icon.material = _create_desaturate_material(0.34, Color(0.90, 0.92, 0.94, 1.0))
	_item_icon.visible = false
	add_child(_item_icon)

	_placeholder_label = Label.new()
	_placeholder_label.name = "PlaceholderLabel"
	_placeholder_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_placeholder_label.anchor_left = 0.5
	_placeholder_label.anchor_top = 0.5
	_placeholder_label.anchor_right = 0.5
	_placeholder_label.anchor_bottom = 0.5
	_placeholder_label.offset_left = -half_hole
	_placeholder_label.offset_top = -half_hole
	_placeholder_label.offset_right = half_hole
	_placeholder_label.offset_bottom = half_hole
	_placeholder_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placeholder_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_placeholder_label.add_theme_font_size_override(&"font_size", 11)
	_placeholder_label.add_theme_color_override(&"font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_placeholder_label.add_theme_constant_override(&"outline_size", 2)
	_placeholder_label.visible = false
	add_child(_placeholder_label)

	_cooldown_overlay = Panel.new()
	_cooldown_overlay.name = "CooldownOverlay"
	_cooldown_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cooldown_overlay.anchor_left = 0.5
	_cooldown_overlay.anchor_top = 0.5
	_cooldown_overlay.anchor_right = 0.5
	_cooldown_overlay.anchor_bottom = 0.5
	_cooldown_overlay.offset_left = -half_hole
	_cooldown_overlay.offset_top = -half_hole
	_cooldown_overlay.offset_right = half_hole
	_cooldown_overlay.offset_bottom = half_hole
	var cd_style := StyleBoxFlat.new()
	cd_style.bg_color = Color(0.02, 0.04, 0.07, 0.82)
	cd_style.corner_radius_top_left = 999
	cd_style.corner_radius_top_right = 999
	cd_style.corner_radius_bottom_right = 999
	cd_style.corner_radius_bottom_left = 999
	_cooldown_overlay.add_theme_stylebox_override(&"panel", cd_style)
	_cooldown_overlay.visible = false
	add_child(_cooldown_overlay)

	_cooldown_label = Label.new()
	_cooldown_label.name = "CooldownLabel"
	_cooldown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cooldown_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cooldown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cooldown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cooldown_label.add_theme_font_size_override(&"font_size", 11)
	_cooldown_label.add_theme_color_override(&"font_color", Color(0.92, 0.96, 1.0, 1.0))
	_cooldown_overlay.add_child(_cooldown_label)

	_buoy_frame = TextureRect.new()
	_buoy_frame.name = "BuoyFrame"
	_buoy_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_buoy_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_buoy_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_buoy_frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_buoy_frame.material = _create_desaturate_material(0.40, Color(0.88, 0.90, 0.92, 1.0))
	_buoy_frame.texture = _get_buoy_texture()
	add_child(_buoy_frame)

	_key_badge = Label.new()
	_key_badge.name = "KeyBadge"
	_key_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_key_badge.position = Vector2(4.0, 2.0)
	_key_badge.custom_minimum_size = Vector2(20.0, 20.0)
	_key_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_key_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_key_badge.text = str(slot_index + 1)
	_key_badge.add_theme_font_size_override(&"font_size", 12)
	_key_badge.add_theme_color_override(&"font_color", Color(0.95, 0.97, 1.0, 0.95))
	_key_badge.add_theme_color_override(&"font_outline_color", Color(0.02, 0.04, 0.06, 0.95))
	_key_badge.add_theme_constant_override(&"outline_size", 3)
	add_child(_key_badge)

	_charges_badge = Label.new()
	_charges_badge.name = "ChargesBadge"
	_charges_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_charges_badge.anchor_left = 1.0
	_charges_badge.anchor_top = 1.0
	_charges_badge.anchor_right = 1.0
	_charges_badge.anchor_bottom = 1.0
	_charges_badge.offset_left = -32.0
	_charges_badge.offset_top = -22.0
	_charges_badge.offset_right = -2.0
	_charges_badge.offset_bottom = -2.0
	_charges_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_charges_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_charges_badge.add_theme_font_size_override(&"font_size", 12)
	_charges_badge.add_theme_color_override(&"font_outline_color", Color(0.02, 0.04, 0.06, 0.95))
	_charges_badge.add_theme_constant_override(&"outline_size", 3)
	_charges_badge.visible = false
	add_child(_charges_badge)


static func _create_desaturate_material(amount: float, tint: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = HUD_DESATURATE_SHADER
	mat.set_shader_parameter(&"desaturate_amount", clampf(amount, 0.0, 1.0))
	mat.set_shader_parameter(&"tint_color", tint)
	return mat


static func _get_buoy_texture() -> Texture2D:
	if _cached_buoy_texture == null:
		_cached_buoy_texture = ItemBase.load_icon_safe(BUOY_FRAME_PATH)
	return _cached_buoy_texture


func set_slot_index(idx: int) -> void:
	slot_index = idx
	if _key_badge != null:
		_key_badge.text = str(idx + 1)


func set_item(target_item: ItemBase) -> void:
	if _item != null and _item.state_changed.is_connected(_on_item_state_changed):
		_item.state_changed.disconnect(_on_item_state_changed)
	_item = target_item
	if _item != null and not _item.state_changed.is_connected(_on_item_state_changed):
		_item.state_changed.connect(_on_item_state_changed)
	refresh_visuals()


func get_item() -> ItemBase:
	return _item


func set_hotbar_disabled(disabled: bool) -> void:
	_hotbar_disabled = disabled
	_sync_mouse_filter()
	refresh_visuals()


func is_visually_active() -> bool:
	return (
		(_item != null and _item.is_active)
		or _hold_progress > 0.005
		or _is_swap_source
		or _error_flash_timer > 0.0
		or _reorder_mode
	)


func set_reorder_mode(enabled: bool) -> void:
	_reorder_mode = enabled
	_sync_mouse_filter()
	refresh_visuals()


func set_swap_source(is_source: bool) -> void:
	_is_swap_source = is_source
	refresh_visuals()


func set_hold_progress(progress: float) -> void:
	var clamped: float = clampf(progress, 0.0, 1.0)
	if not is_equal_approx(_hold_progress, clamped):
		_hold_progress = clamped
		refresh_visuals()


func set_requirements_ok(ok: bool) -> void:
	if _requirements_ok != ok:
		_requirements_ok = ok
		refresh_visuals()


func trigger_error_flash() -> void:
	_error_flash_timer = 0.42
	refresh_visuals()


func _process(delta: float) -> void:
	if _error_flash_timer > 0.0:
		_error_flash_timer = maxf(_error_flash_timer - delta, 0.0)
		if _error_flash_timer <= 0.0:
			refresh_visuals()
		else:
			queue_redraw()


func _sync_mouse_filter() -> void:
	if _reorder_mode and not _hotbar_disabled:
		mouse_filter = Control.MOUSE_FILTER_STOP
	else:
		mouse_filter = Control.MOUSE_FILTER_IGNORE


func _on_item_state_changed() -> void:
	refresh_visuals()


func refresh_visuals() -> void:
	if _item == null:
		_item_icon.visible = false
		_placeholder_label.visible = false
		_cooldown_overlay.visible = false
		_charges_badge.visible = false
		_hole_backdrop.modulate = Color(1.0, 1.0, 1.0, 0.40)
		if _hotbar_disabled:
			modulate = Color(0.58, 0.62, 0.66, OPACITY_DISABLED)
		elif is_visually_active():
			modulate = Color(0.96, 0.97, 0.98, OPACITY_ACTIVE)
		else:
			modulate = Color(0.82, 0.86, 0.90, OPACITY_INACTIVE_EMPTY)
		queue_redraw()
		return

	_hole_backdrop.modulate = Color(1.0, 1.0, 1.0, 1.0)

	if _item.icon != null:
		_item_icon.texture = _item.icon
		_item_icon.visible = true
		_placeholder_label.visible = false
	else:
		_item_icon.visible = false
		_placeholder_label.visible = true
		var ph: String = _item.get_placeholder_text()
		_placeholder_label.text = ph if ph != "" else _item.get_short_label().left(4).to_upper()
		var raw_col: Color = _item.placeholder_color
		var ph_luma: float = raw_col.r * 0.2126 + raw_col.g * 0.7152 + raw_col.b * 0.0722
		var muted_ph := Color(
			lerpf(raw_col.r, ph_luma, 0.32),
			lerpf(raw_col.g, ph_luma, 0.32),
			lerpf(raw_col.b, ph_luma, 0.32),
			raw_col.a
		)
		_placeholder_label.add_theme_color_override(&"font_color", muted_ph)

	var on_cd: bool = _item.is_on_cooldown()
	_cooldown_overlay.visible = on_cd
	if on_cd:
		_cooldown_label.text = ItemBase.format_time(_item.cooldown_remaining)

	var remaining: int = _item.get_remaining_charges()
	if _item is ContinuousItem:
		_charges_badge.visible = _item.is_active
		if _item.is_active:
			_charges_badge.text = LocalizationManager.t("common.on", {}, "ON")
			_charges_badge.add_theme_color_override(&"font_color", Color(1.0, 0.90, 0.42, 1.0))
	elif remaining >= 0:
		_charges_badge.visible = true
		_charges_badge.text = str(remaining)
		_charges_badge.add_theme_color_override(
			&"font_color",
			Color(0.95, 0.38, 0.34, 1.0) if remaining == 0 else Color(0.88, 0.96, 1.0, 1.0)
		)
	else:
		_charges_badge.visible = false

	if _hotbar_disabled:
		modulate = Color(0.58, 0.62, 0.66, OPACITY_DISABLED)
	elif is_visually_active():
		modulate = Color(0.96, 0.97, 0.98, OPACITY_ACTIVE)
	elif _item.is_depleted():
		modulate = Color(0.55, 0.57, 0.60, OPACITY_DEPLETED)
	elif not _requirements_ok:
		modulate = Color(0.76, 0.80, 0.84, OPACITY_UNMET)
	else:
		modulate = Color(0.86, 0.89, 0.92, OPACITY_INACTIVE_OCCUPIED)

	queue_redraw()


func _draw() -> void:
	var center: Vector2 = size * 0.5
	var radius: float = (HOLE_PIXEL_SIZE * 0.5) + 4.0

	if _item != null and _item.is_active:
		draw_arc(center, radius, 0.0, TAU, 36, Color(0.86, 0.78, 0.48, 0.92), 3.0, true)

	if _hold_progress > 0.005:
		var end_angle: float = -PI * 0.5 + TAU * _hold_progress
		draw_arc(center, radius + 3.0, -PI * 0.5, end_angle, 36, Color(0.52, 0.76, 0.82, 0.94), 3.5, true)

	if _is_swap_source:
		draw_arc(center, (size.x * 0.5) - 3.0, 0.0, TAU, 40, Color(0.52, 0.76, 0.82, 0.94), 3.0, true)

	if _error_flash_timer > 0.0:
		var alpha: float = clampf(_error_flash_timer / 0.42, 0.0, 1.0)
		draw_arc(center, radius + 2.0, 0.0, TAU, 36, Color(0.86, 0.34, 0.30, alpha), 3.5, true)


func _gui_input(event: InputEvent) -> void:
	if _hotbar_disabled or not _reorder_mode:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			slot_reorder_clicked.emit(slot_index)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mouse_pressing = true
				_drag_started = false
				slot_press_started.emit(slot_index)
			else:
				if _mouse_pressing and not _drag_started:
					slot_press_ended.emit(slot_index)
				_mouse_pressing = false
				_drag_started = false


func _get_drag_data(_at_position: Vector2) -> Variant:
	if _hotbar_disabled or not _reorder_mode or _item == null:
		return null
	_drag_started = true
	slot_press_ended.emit(slot_index)

	var preview := TextureRect.new()
	preview.custom_minimum_size = Vector2(44.0, 44.0)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if _item.icon != null:
		preview.texture = _item.icon
	else:
		preview.texture = _get_buoy_texture()
	preview.modulate = Color(1.0, 1.0, 1.0, 0.85)
	set_drag_preview(preview)

	return {"type": "hotbar_slot", "from_index": slot_index}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if _hotbar_disabled or not _reorder_mode:
		return false
	if not (data is Dictionary):
		return false
	var d: Dictionary = data as Dictionary
	if str(d.get("type", "")) != "hotbar_slot":
		return false
	var from_idx: int = int(d.get("from_index", -1))
	return from_idx >= 0 and from_idx < HotbarData.SLOT_COUNT and from_idx != slot_index


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not _can_drop_data(Vector2.ZERO, data):
		return
	var d: Dictionary = data as Dictionary
	var from_idx: int = int(d.get("from_index", -1))
	slot_swap_requested.emit(from_idx, slot_index)
