class_name ShopUI
extends Control
## Interface modal minimalista do NPC vendedor do cais (compatível com AgX).

signal modal_closed(reason: StringName)
signal purchase_completed(shop_id: StringName, price: int)

const DEFAULT_CATALOG_PATHS: Array[String] = [
	"res://items/shop/shop_calmative.tres",
	"res://items/shop/shop_caffeine.tres",
	"res://items/shop/shop_flashlight.tres",
	"res://items/shop/shop_farol_upgrade.tres",
	"res://items/shop/shop_repair_winch.tres",
]

@export var catalog: Array[ShopItemData] = []

var _player: Player = null
var _boat: Boat = null
var _economy: EconomyManager = null
var _is_open: bool = false
var _saved_input_blocked: bool = false

var _panel: PanelContainer = null
var _title_label: Label = null
var _balance_label: Label = null
var _status_label: Label = null
var _list_container: VBoxContainer = null
var _close_btn: Button = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_ensure_default_catalog()
	_build_ui()
	_set_tree_mouse_filter(self, Control.MOUSE_FILTER_IGNORE)
	LocalizationManager.connect_language_changed(_on_language_changed)


func _exit_tree() -> void:
	LocalizationManager.disconnect_language_changed(_on_language_changed)


func _ensure_default_catalog() -> void:
	if not catalog.is_empty():
		return
	for path: String in DEFAULT_CATALOG_PATHS:
		if ResourceLoader.exists(path):
			var res: ShopItemData = ResourceLoader.load(path) as ShopItemData
			if res != null:
				catalog.append(res)


func bind_systems(target_player: Player, target_boat: Boat, target_economy: EconomyManager) -> void:
	if _economy != null and is_instance_valid(_economy):
		if _economy.balance_changed.is_connected(_on_balance_changed):
			_economy.balance_changed.disconnect(_on_balance_changed)
	_player = target_player
	_boat = target_boat
	_economy = target_economy
	if _economy != null and not _economy.balance_changed.is_connected(_on_balance_changed):
		_economy.balance_changed.connect(_on_balance_changed)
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


func _on_balance_changed(_new_balance: int) -> void:
	if _is_open:
		refresh_ui()


func _on_language_changed(_lang_code: String) -> void:
	if _title_label != null:
		_title_label.text = LocalizationManager.t("shop.title")
	if _close_btn != null:
		_close_btn.text = LocalizationManager.t("common.back")
	if _is_open:
		refresh_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "ShopBackdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.032, 0.045, 0.58)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.name = "ShopPanel"
	_panel.custom_minimum_size = Vector2(560.0, 420.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.062, 0.080, 0.94)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.28, 0.36, 0.42, 0.85)
	style.corner_radius_top_left = 5
	style.corner_radius_top_right = 5
	style.corner_radius_bottom_right = 5
	style.corner_radius_bottom_left = 5
	_panel.add_theme_stylebox_override(&"panel", style)
	center.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override(&"margin_left", 20)
	margin.add_theme_constant_override(&"margin_right", 20)
	margin.add_theme_constant_override(&"margin_top", 18)
	margin.add_theme_constant_override(&"margin_bottom", 18)
	_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 10)
	margin.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)

	_title_label = Label.new()
	_title_label.text = LocalizationManager.t("shop.title")
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.add_theme_font_size_override(&"font_size", 18)
	_title_label.add_theme_color_override(&"font_color", Color(0.84, 0.88, 0.91, 1.0))
	header.add_child(_title_label)

	_balance_label = Label.new()
	_balance_label.add_theme_font_size_override(&"font_size", 14)
	_balance_label.add_theme_color_override(&"font_color", Color(0.76, 0.80, 0.64, 1.0))
	header.add_child(_balance_label)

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
	_status_label.add_theme_color_override(&"font_color", Color(0.70, 0.82, 0.86, 0.95))
	vbox.add_child(_status_label)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(footer)

	_close_btn = Button.new()
	_close_btn.name = "ShopCloseButton"
	_close_btn.text = LocalizationManager.t("common.back")
	_close_btn.custom_minimum_size = Vector2(110.0, 34.0)
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.pressed.connect(close_modal.bind(&"button"))
	footer.add_child(_close_btn)


func refresh_ui() -> void:
	if _list_container == null:
		return
	var bal: int = _economy.balance if _economy != null else 0
	if _balance_label != null:
		_balance_label.text = LocalizationManager.t("shop.balance", {"balance": bal})

	for child: Node in _list_container.get_children():
		_list_container.remove_child(child)
		child.queue_free()

	for entry: ShopItemData in catalog:
		if entry == null:
			continue
		var row_state: Dictionary = evaluate_entry_state(entry)
		var can_buy: bool = bool(row_state.get("can_buy", false))
		var status_text: String = str(row_state.get("status_text", ""))

		var row_panel := PanelContainer.new()
		var r_style := StyleBoxFlat.new()
		r_style.bg_color = Color(0.068, 0.088, 0.108, 0.86)
		r_style.border_width_left = 1
		r_style.border_width_top = 1
		r_style.border_width_right = 1
		r_style.border_width_bottom = 1
		r_style.border_color = Color(0.22, 0.29, 0.34, 0.72)
		row_panel.add_theme_stylebox_override(&"panel", r_style)
		_list_container.add_child(row_panel)

		var rm := MarginContainer.new()
		rm.add_theme_constant_override(&"margin_left", 10)
		rm.add_theme_constant_override(&"margin_right", 10)
		rm.add_theme_constant_override(&"margin_top", 8)
		rm.add_theme_constant_override(&"margin_bottom", 8)
		row_panel.add_child(rm)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override(&"separation", 12)
		rm.add_child(hbox)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbox.add_child(info)

		var name_lbl := Label.new()
		name_lbl.text = LocalizationManager.t(entry.title_key, {}, String(entry.shop_id))
		name_lbl.add_theme_font_size_override(&"font_size", 14)
		name_lbl.add_theme_color_override(&"font_color", Color(0.84, 0.88, 0.91, 1.0))
		info.add_child(name_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = LocalizationManager.t(entry.description_key, {}, "")
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override(&"font_size", 11)
		desc_lbl.add_theme_color_override(&"font_color", Color(0.66, 0.74, 0.79, 0.92))
		info.add_child(desc_lbl)

		var btn := Button.new()
		btn.name = "BuyBtn_%s" % String(entry.shop_id)
		btn.custom_minimum_size = Vector2(150.0, 36.0)
		btn.focus_mode = Control.FOCUS_NONE
		btn.disabled = not can_buy
		btn.text = status_text if not can_buy else LocalizationManager.t("shop.buy_price", {"price": entry.price})
		btn.pressed.connect(purchase_entry.bind(entry.shop_id))
		hbox.add_child(btn)


func evaluate_entry_state(entry: ShopItemData) -> Dictionary:
	if entry == null:
		return {"can_buy": false, "reason_key": "shop.status.unavailable", "status_text": LocalizationManager.t("shop.status.unavailable")}

	var affordable: bool = _economy != null and _economy.can_afford(entry.price)
	match entry.entry_type:
		ShopItemData.EntryType.CONSUMABLE_REFILL:
			if _player == null or _player.item_controller == null:
				return {"can_buy": false, "reason_key": "shop.status.unavailable", "status_text": LocalizationManager.t("shop.status.unavailable")}
			var st: StringName = _player.item_controller.get_shop_item_status(entry.target_item_id, false)
			if st == &"full":
				return {"can_buy": false, "reason_key": "shop.status.full", "status_text": LocalizationManager.t("shop.status.full")}
			if st == &"no_space":
				return {"can_buy": false, "reason_key": "shop.status.no_space", "status_text": LocalizationManager.t("shop.status.no_space")}
			if not affordable:
				return {"can_buy": false, "reason_key": "economy.insufficient_funds", "status_text": LocalizationManager.t("shop.status.no_funds", {"price": entry.price})}
			return {"can_buy": true, "reason_key": "", "status_text": ""}

		ShopItemData.EntryType.EQUIPMENT_ITEM:
			if _player == null or _player.item_controller == null:
				return {"can_buy": false, "reason_key": "shop.status.unavailable", "status_text": LocalizationManager.t("shop.status.unavailable")}
			var eq_st: StringName = _player.item_controller.get_shop_item_status(entry.target_item_id, true)
			if eq_st == &"already_owned":
				return {"can_buy": false, "reason_key": "shop.status.owned", "status_text": LocalizationManager.t("shop.status.owned")}
			if eq_st == &"no_space":
				return {"can_buy": false, "reason_key": "shop.status.no_space", "status_text": LocalizationManager.t("shop.status.no_space")}
			if not affordable:
				return {"can_buy": false, "reason_key": "economy.insufficient_funds", "status_text": LocalizationManager.t("shop.status.no_funds", {"price": entry.price})}
			return {"can_buy": true, "reason_key": "", "status_text": ""}

		ShopItemData.EntryType.BOAT_LIGHT_UPGRADE:
			if _boat == null or entry.boat_light_upgrade == null or not entry.boat_light_upgrade.is_valid():
				return {"can_buy": false, "reason_key": "shop.status.unavailable", "status_text": LocalizationManager.t("shop.status.unavailable")}
			if _boat.has_light_upgrade(entry.boat_light_upgrade.upgrade_id):
				return {"can_buy": false, "reason_key": "shop.status.owned", "status_text": LocalizationManager.t("shop.status.owned")}
			if not affordable:
				return {"can_buy": false, "reason_key": "economy.insufficient_funds", "status_text": LocalizationManager.t("shop.status.no_funds", {"price": entry.price})}
			return {"can_buy": true, "reason_key": "", "status_text": ""}

		ShopItemData.EntryType.SERVICE_REPAIR_WINCH:
			var motor: Node = _resolve_winch_motor()
			if motor == null:
				return {"can_buy": false, "reason_key": "shop.status.unavailable", "status_text": LocalizationManager.t("shop.status.unavailable")}
			var broken: bool = bool(motor.get("motor_broken"))
			if not broken:
				return {"can_buy": false, "reason_key": "shop.status.motor_ok", "status_text": LocalizationManager.t("shop.status.motor_ok")}
			if not affordable:
				return {"can_buy": false, "reason_key": "economy.insufficient_funds", "status_text": LocalizationManager.t("shop.status.no_funds", {"price": entry.price})}
			return {"can_buy": true, "reason_key": "", "status_text": ""}

	return {"can_buy": false, "reason_key": "shop.status.unavailable", "status_text": LocalizationManager.t("shop.status.unavailable")}


func purchase_entry(shop_id: StringName) -> bool:
	var entry: ShopItemData = null
	for candidate: ShopItemData in catalog:
		if candidate != null and candidate.shop_id == shop_id:
			entry = candidate
			break
	if entry == null:
		return false

	var state: Dictionary = evaluate_entry_state(entry)
	if not bool(state.get("can_buy", false)):
		if _status_label != null:
			_status_label.text = LocalizationManager.t(str(state.get("reason_key", "shop.status.unavailable")))
		return false

	if _economy == null or not _economy.spend(entry.price, "shop:%s" % String(entry.shop_id)):
		if _status_label != null:
			_status_label.text = LocalizationManager.t("economy.insufficient_funds")
		refresh_ui()
		return false

	var applied: bool = false
	match entry.entry_type:
		ShopItemData.EntryType.CONSUMABLE_REFILL, ShopItemData.EntryType.EQUIPMENT_ITEM:
			applied = _player != null and _player.item_controller != null and _player.item_controller.grant_or_refill_item(entry.target_item_id)
		ShopItemData.EntryType.BOAT_LIGHT_UPGRADE:
			applied = _boat != null and _boat.apply_light_upgrade(entry.boat_light_upgrade)
		ShopItemData.EntryType.SERVICE_REPAIR_WINCH:
			var motor: Node = _resolve_winch_motor()
			if motor != null and motor.has_method(&"repair_motor"):
				motor.call(&"repair_motor")
				applied = true

	if not applied:
		_economy.earn(entry.price, "refund:%s" % String(entry.shop_id))
		if _status_label != null:
			_status_label.text = LocalizationManager.t("shop.status.unavailable")
		refresh_ui()
		return false

	if _status_label != null:
		_status_label.text = LocalizationManager.t("shop.purchase_ok", {
			"name": LocalizationManager.t(entry.title_key, {}, String(entry.shop_id)),
		})
	purchase_completed.emit(entry.shop_id, entry.price)
	refresh_ui()
	return true


func _resolve_winch_motor() -> Node:
	if _boat != null and _boat.has_method(&"get_tether_reel"):
		var reel: TetherReel = _boat.get_tether_reel()
		if reel != null and reel.has_method(&"get_motor_controller"):
			return reel.get_motor_controller()
	return null


func _set_tree_mouse_filter(node: Node, mode: Control.MouseFilter) -> void:
	if node is Control:
		(node as Control).mouse_filter = mode
	for child: Node in node.get_children():
		_set_tree_mouse_filter(child, mode)
