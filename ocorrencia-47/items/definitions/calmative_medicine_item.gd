class_name CalmativeMedicineItem
extends MultiUseItem
## Remédio Calmante: 3 usos, 1 a cada 20 min (@export), reduz psicose em 20 pts ao longo de 1 min.

@export_range(1.0, 100.0, 1.0) var psychosis_reduction_points: float = 20.0
@export_range(1.0, 300.0, 1.0) var psychosis_reduction_duration_seconds: float = 60.0


func _init() -> void:
	max_charges = 3
	super._init()
	item_id = &"calmative_medicine"
	display_name_key = "items.calmative_medicine.display_name"
	short_label_key = "items.calmative_medicine.short_label"
	description_key = "items.calmative_medicine.description"
	placeholder_text_key = "items.calmative_medicine.placeholder"
	display_name = LocalizationManager.t(display_name_key, {}, "Remédio Calmante")
	short_label = LocalizationManager.t(short_label_key, {}, "Calmante")
	description = LocalizationManager.t(description_key, {}, "Reduz a psicose em 20 pontos gradualmente ao longo de 1 minuto.")
	activation_mode = ActivationMode.HOLD
	hold_duration_seconds = 1.25
	cooldown_seconds = 300
	icon = null
	placeholder_text = LocalizationManager.t(placeholder_text_key, {}, "CALM")
	placeholder_color = Color(0.45, 0.86, 0.82, 1.0)


func _validate_custom_requirements(context: ItemUseContext) -> Dictionary:
	if context.is_in_water():
		return {
			"ok": false,
			"reason": LocalizationManager.t("items.calmative_medicine.requirement_failed"),
		}
	return {"ok": true, "reason": ""}


func _apply_effect(context: ItemUseContext) -> Dictionary:
	if context == null or context.effects_target == null or not context.effects_target.has_method(&"apply_calmative_effect"):
		return {"ok": false, "message": LocalizationManager.t("items.common.effects_unavailable")}
	context.effects_target.call(
		&"apply_calmative_effect",
		psychosis_reduction_points,
		psychosis_reduction_duration_seconds
	)
	return {
		"ok": true,
		"message": LocalizationManager.t("items.calmative_medicine.used_ok", {
			"points": "%.0f" % psychosis_reduction_points,
			"seconds": "%.0f" % psychosis_reduction_duration_seconds,
		}),
	}
