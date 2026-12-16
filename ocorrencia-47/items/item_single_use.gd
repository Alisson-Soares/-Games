class_name SingleUseItem
extends ItemBase
## Item consumível de uso único (1 carga; esgota ao consumir).

var consumed: bool = false


func get_category() -> ItemCategory:
	return ItemCategory.SINGLE_USE


func get_max_charges() -> int:
	return 1


func get_remaining_charges() -> int:
	return 0 if consumed else 1


func is_depleted() -> bool:
	return consumed


func restore_charges() -> void:
	consumed = false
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

	consumed = true
	if cooldown_seconds > 0.0:
		cooldown_remaining = cooldown_seconds
	state_changed.emit()
	return {
		"ok": true,
		"message": str(effect.get("message", LocalizationManager.t("items.common.consumed", {"name": get_display_name()}))),
		"consumed": true,
		"depleted": true,
	}


func _apply_effect(_context: ItemUseContext) -> Dictionary:
	return {"ok": true, "message": LocalizationManager.t("items.common.consumed", {"name": get_display_name()})}
