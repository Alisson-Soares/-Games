class_name MultiUseItem
extends ItemBase
## Item consumível de uso variado (múltiplas cargas > 1 com intervalo entre usos).

@export_range(2, 99, 1) var max_charges: int = 3

var remaining_charges: int = 3


func _init() -> void:
	remaining_charges = max_charges


func get_category() -> ItemCategory:
	return ItemCategory.MULTI_USE


func get_max_charges() -> int:
	return max_charges


func get_remaining_charges() -> int:
	return remaining_charges


func is_depleted() -> bool:
	return remaining_charges <= 0


func restore_charges() -> void:
	remaining_charges = max_charges
	cooldown_remaining = 0.0
	state_changed.emit()


func try_activate(context: ItemUseContext) -> Dictionary:
	var validation: Dictionary = validate_requirements(context)
	if not bool(validation.get("ok", false)):
		return {
			"ok": false,
			"message": str(validation.get("reason", "")),
			"consumed": false,
			"depleted": is_depleted(),
		}

	var effect: Dictionary = _apply_effect(context)
	if not bool(effect.get("ok", false)):
		return {
			"ok": false,
			"message": str(effect.get("message", LocalizationManager.t("items.common.use_failed"))),
			"consumed": false,
			"depleted": is_depleted(),
		}

	remaining_charges = maxi(remaining_charges - 1, 0)
	if cooldown_seconds > 0.0:
		cooldown_remaining = cooldown_seconds
	state_changed.emit()
	return {
		"ok": true,
		"message": str(effect.get("message", LocalizationManager.t("items.common.used", {"name": get_display_name()}))),
		"consumed": true,
		"depleted": is_depleted(),
	}


func _apply_effect(_context: ItemUseContext) -> Dictionary:
	return {"ok": true, "message": LocalizationManager.t("items.common.used", {"name": get_display_name()})}
