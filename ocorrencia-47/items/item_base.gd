class_name ItemBase
extends Resource
## Classe base abstrata para itens utilizáveis/consumíveis da hotbar e futuro inventário.

signal state_changed()

enum ActivationMode {
	CLICK = 0,
	HOLD = 1,
}

enum ItemCategory {
	SINGLE_USE = 0,
	MULTI_USE = 1,
	CONTINUOUS = 2,
}

@export_group("Identity & Visual")
@export var item_id: StringName = &""
@export var display_name: String = ""
@export var display_name_key: String = ""
@export var short_label: String = ""
@export var short_label_key: String = ""
@export var description: String = ""
@export var description_key: String = ""
@export var icon: Texture2D = null
@export var placeholder_text: String = ""
@export var placeholder_text_key: String = ""
@export var placeholder_color: Color = Color(0.75, 0.85, 0.92, 1.0)

@export_group("Usage & Timing")
@export var activation_mode: ActivationMode = ActivationMode.CLICK
@export_range(0.1, 10.0, 0.05) var hold_duration_seconds: float = 1.2
@export_range(0.0, 3600.0, 1.0) var cooldown_seconds: float = 0.0
@export var remove_when_depleted: bool = true

var cooldown_remaining: float = 0.0
var is_active: bool = false


func get_category() -> ItemCategory:
	return ItemCategory.SINGLE_USE


func get_max_charges() -> int:
	return -1


func get_remaining_charges() -> int:
	return -1


func is_depleted() -> bool:
	return false


func is_on_cooldown() -> bool:
	return cooldown_remaining > 0.001


func get_cooldown_ratio() -> float:
	if cooldown_seconds <= 0.001:
		return 0.0
	return clampf(cooldown_remaining / cooldown_seconds, 0.0, 1.0)


func reset_cooldown() -> void:
	if not is_zero_approx(cooldown_remaining):
		cooldown_remaining = 0.0
		state_changed.emit()


func restore_charges() -> void:
	cooldown_remaining = 0.0
	state_changed.emit()


func get_display_name() -> String:
	if not display_name_key.is_empty():
		return LocalizationManager.t(display_name_key, {}, display_name)
	return display_name


func get_short_label() -> String:
	if not short_label_key.is_empty():
		return LocalizationManager.t(short_label_key, {}, short_label)
	return short_label


func get_description() -> String:
	if not description_key.is_empty():
		return LocalizationManager.t(description_key, {}, description)
	return description


func get_placeholder_text() -> String:
	if not placeholder_text_key.is_empty():
		return LocalizationManager.t(placeholder_text_key, {}, placeholder_text)
	return placeholder_text


func validate_requirements(context: ItemUseContext) -> Dictionary:
	if context == null or context.player == null:
		return {"ok": false, "reason": LocalizationManager.t("items.common.context_unavailable")}
	if context.player.is_dead:
		return {"ok": false, "reason": LocalizationManager.t("items.common.unavailable_unconscious")}
	if context.is_piloting():
		return {"ok": false, "reason": LocalizationManager.t("items.common.hotbar_disabled_piloting")}
	if is_depleted():
		return {"ok": false, "reason": LocalizationManager.t("items.common.no_charges_left", {"name": get_display_name()})}
	if is_on_cooldown():
		return {
			"ok": false,
			"reason": LocalizationManager.t("items.common.on_cooldown", {
				"name": get_display_name(),
				"time": format_time(cooldown_remaining),
			}),
		}
	return _validate_custom_requirements(context)


func _validate_custom_requirements(_context: ItemUseContext) -> Dictionary:
	return {"ok": true, "reason": ""}


func can_use(context: ItemUseContext) -> bool:
	var res: Dictionary = validate_requirements(context)
	return bool(res.get("ok", false))


func try_activate(_context: ItemUseContext) -> Dictionary:
	return {
		"ok": false,
		"message": LocalizationManager.t("items.common.not_implemented"),
		"consumed": false,
		"depleted": is_depleted(),
	}


func tick(delta: float, _context: ItemUseContext) -> void:
	if delta <= 0.0:
		return
	if cooldown_remaining > 0.0:
		cooldown_remaining = maxf(cooldown_remaining - delta, 0.0)
		state_changed.emit()


func force_deactivate(_context: ItemUseContext, _reason: String = "") -> void:
	if is_active:
		is_active = false
		state_changed.emit()


static func format_time(seconds: float) -> String:
	var total: int = ceili(maxf(seconds, 0.0))
	if total >= 60:
		var mins: int = total / 60
		var secs: int = total % 60
		return "%d:%02d" % [mins, secs]
	return "%ds" % total


static func load_icon_safe(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var loaded: Resource = ResourceLoader.load(res_path)
		if loaded is Texture2D:
			return loaded as Texture2D
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img := Image.new()
		if img.load(abs_path) == OK:
			return ImageTexture.create_from_image(img)
	return null
