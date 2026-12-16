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
	display_name_key = "items.caffeine.display_name"
	short_label_key = "items.caffeine.short_label"
	description_key = "items.caffeine.description"
	placeholder_text_key = "items.caffeine.placeholder"
	display_name = LocalizationManager.t(display_name_key, {}, "Cafeína")
	short_label = LocalizationManager.t(short_label_key, {}, "Cafeína")
	description = LocalizationManager.t(description_key, {}, "Aumenta velocidade do jogador por 3 min (água/mergulho), sem afetar o barco.")
	activation_mode = ActivationMode.HOLD
	hold_duration_seconds = 1.25
	cooldown_seconds = 210
	icon = null
	placeholder_text = LocalizationManager.t(placeholder_text_key, {}, "CAF")
	placeholder_color = Color(0.95, 0.72, 0.36, 1.0)


func _validate_custom_requirements(context: ItemUseContext) -> Dictionary:
	if context.is_in_water() or not context.is_on_boat():
		return {
			"ok": false,
			"reason": LocalizationManager.t("items.caffeine.requirement_failed"),
		}
	return {"ok": true, "reason": ""}


func _apply_effect(context: ItemUseContext) -> Dictionary:
	if context == null or context.effects_target == null or not context.effects_target.has_method(&"apply_caffeine_effect"):
		return {"ok": false, "message": LocalizationManager.t("items.common.effects_unavailable")}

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
			"message": LocalizationManager.t("items.caffeine.used_penalty"),
		}
	return {
		"ok": true,
		"message": LocalizationManager.t("items.caffeine.used_ok", {
			"time": ItemBase.format_time(speed_buff_duration_seconds),
		}),
	}
