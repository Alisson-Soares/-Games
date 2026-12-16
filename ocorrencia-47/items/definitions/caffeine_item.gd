class_name CaffeineItem
extends MultiUseItem
## Cafeína: 3 usos, 1 a cada 15 min (@export); +velocidade por 3 min (água/mergulho), penalidade de visão em <5 min.

@export_range(1.05, 2.5, 0.05) var speed_buff_multiplier: float = 1.35
@export_range(5.0, 600.0, 5.0) var speed_buff_duration_seconds: float = 180.0
@export_range(5.0, 900.0, 5.0) var repeat_penalty_window_seconds: float = 300.0
@export_range(5.0, 300.0, 5.0) var vision_penalty_duration_seconds: float = 90.0
@export_range(0.1, 1.0, 0.05) var vision_penalty_strength: float = 0.85


func _init() -> void:
	max_charges = 3
	super._init()
	item_id = &"caffeine"
	display_name = "Cafeína"
	short_label = "Cafeína"
	description = "Aumenta velocidade do jogador por 3 min (água/mergulho), sem afetar o barco."
	activation_mode = ActivationMode.HOLD
	hold_duration_seconds = 1.25
	cooldown_seconds = 210
	icon = null
	placeholder_text = "CAF"
	placeholder_color = Color(0.95, 0.72, 0.36, 1.0)


func _validate_custom_requirements(context: ItemUseContext) -> Dictionary:
	if context.is_in_water() or not context.is_on_boat():
		return {
			"ok": false,
			"reason": "Cafeína: só pode ser consumida a bordo do barco.",
		}
	return {"ok": true, "reason": ""}


func _apply_effect(context: ItemUseContext) -> Dictionary:
	if context == null or context.effects_target == null or not context.effects_target.has_method(&"apply_caffeine_effect"):
		return {"ok": false, "message": "Controlador de efeitos indisponível."}

	var triggered_penalty: bool = bool(context.effects_target.call(
		&"apply_caffeine_effect",
		speed_buff_multiplier,
		speed_buff_duration_seconds,
		repeat_penalty_window_seconds,
		vision_penalty_duration_seconds,
		vision_penalty_strength
	))
	if triggered_penalty:
		return {
			"ok": true,
			"message": "Cafeína em excesso! Velocidade aumentada, mas visão máxima reduzida.",
		}
	return {
		"ok": true,
		"message": "Cafeína consumida: velocidade aumentada por %s." % ItemBase.format_time(speed_buff_duration_seconds),
	}
