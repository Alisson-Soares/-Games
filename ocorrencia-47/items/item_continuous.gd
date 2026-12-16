class_name ContinuousItem
extends ItemBase
## Item de uso contínuo (sem desgaste de cargas; permanece ativo enquanto válido).

signal auto_deactivated(reason: String)


func _init() -> void:
	remove_when_depleted = false


func get_category() -> ItemCategory:
	return ItemCategory.CONTINUOUS


func get_max_charges() -> int:
	return -1


func get_remaining_charges() -> int:
	return -1


func is_depleted() -> bool:
	return false


func validate_stay_active(context: ItemUseContext) -> Dictionary:
	if context == null or context.player == null:
		return {"ok": false, "reason": LocalizationManager.t("items.common.stay_context_unavailable")}
	if context.player.is_dead:
		return {"ok": false, "reason": LocalizationManager.t("items.common.stay_player_unconscious")}
	if context.is_piloting():
		return {"ok": false, "reason": LocalizationManager.t("items.common.stay_piloting")}
	return _validate_custom_requirements(context)


func try_activate(context: ItemUseContext) -> Dictionary:
	if is_active:
		if context == null or context.is_piloting():
			return {
				"ok": false,
				"message": LocalizationManager.t("items.common.hotbar_disabled_piloting"),
				"consumed": false,
				"depleted": false,
			}
		force_deactivate(context, "")
		return {
			"ok": true,
			"message": LocalizationManager.t("items.common.turned_off", {"name": get_display_name()}),
			"consumed": false,
			"depleted": false,
		}

	var validation: Dictionary = validate_requirements(context)
	if not bool(validation.get("ok", false)):
		return {
			"ok": false,
			"message": str(validation.get("reason", "")),
			"consumed": false,
			"depleted": false,
		}

	is_active = true
	_on_turned_on(context)
	state_changed.emit()
	return {
		"ok": true,
		"message": LocalizationManager.t("items.common.turned_on", {"name": get_display_name()}),
		"consumed": false,
		"depleted": false,
	}


func tick(delta: float, context: ItemUseContext) -> void:
	super.tick(delta, context)
	if not is_active:
		return

	var stay_check: Dictionary = validate_stay_active(context)
	if not bool(stay_check.get("ok", false)):
		var reason: String = str(stay_check.get("reason", LocalizationManager.t("items.common.requirements_unmet")))
		force_deactivate(context, reason)
		auto_deactivated.emit(reason)
		return

	_on_active_tick(delta, context)


func force_deactivate(context: ItemUseContext, reason: String = "") -> void:
	if not is_active:
		return
	is_active = false
	_on_turned_off(context, reason)
	state_changed.emit()


func _on_turned_on(_context: ItemUseContext) -> void:
	pass


func _on_turned_off(_context: ItemUseContext, _reason: String) -> void:
	pass


func _on_active_tick(_delta: float, _context: ItemUseContext) -> void:
	pass
