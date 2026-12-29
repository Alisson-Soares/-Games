class_name EmergencyWinchItem
extends SingleUseItem
## Acionador remoto de emergência (uso único): puxa o jogador vinculado de volta ao barco e queima o motor.


func _init() -> void:
	item_id = &"emergency_winch"
	display_name_key = "items.emergency_winch.display_name"
	short_label_key = "items.emergency_winch.short_label"
	description_key = "items.emergency_winch.description"
	placeholder_text_key = "items.emergency_winch.placeholder"
	display_name = LocalizationManager.t(display_name_key, {}, "Guincho de Emergência")
	short_label = LocalizationManager.t(short_label_key, {}, "Escape")
	description = LocalizationManager.t(description_key, {}, "Puxa você na corda até o barco uma única vez; queima o motor elétrico.")
	placeholder_text = LocalizationManager.t(placeholder_text_key, {}, "EMER")
	placeholder_color = Color(0.86, 0.44, 0.24, 1.0)
	activation_mode = ActivationMode.CLICK
	cooldown_seconds = 0.0
	remove_when_depleted = false


func tick(delta: float, context: ItemUseContext) -> void:
	super.tick(delta, context)
	var motor: WinchMotorController = _resolve_motor(context)
	if motor == null:
		return
	var should_be_consumed: bool = motor.motor_broken or motor.electric_uses_remaining <= 0
	if consumed != should_be_consumed:
		consumed = should_be_consumed
		state_changed.emit()


func _validate_custom_requirements(context: ItemUseContext) -> Dictionary:
	var motor: WinchMotorController = _resolve_motor(context)
	if motor == null:
		return {"ok": false, "reason": LocalizationManager.t("items.common.context_unavailable")}
	return motor.can_trigger_emergency_pull(context.player, context.psicose)


func _apply_effect(context: ItemUseContext) -> Dictionary:
	var motor: WinchMotorController = _resolve_motor(context)
	if motor == null:
		return {"ok": false, "message": LocalizationManager.t("items.common.context_unavailable")}
	return motor.trigger_emergency_pull(context.player, context.psicose)


func _resolve_motor(context: ItemUseContext) -> WinchMotorController:
	if context == null:
		return null
	if context.boat != null and context.boat.has_method(&"get_tether_reel"):
		var reel: TetherReel = context.boat.get_tether_reel()
		if reel != null and reel.has_method(&"get_motor_controller"):
			return reel.get_motor_controller()
	if context.player != null and context.player.tether_cable != null and context.player.tether_cable.has_method(&"get_motor_controller"):
		return context.player.tether_cable.get_motor_controller()
	return null
