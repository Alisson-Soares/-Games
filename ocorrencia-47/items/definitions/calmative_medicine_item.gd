class_name CalmativeMedicineItem
extends MultiUseItem
## Remédio Calmante: 3 usos, 1 a cada 20 min (@export), reduz psicose em 20 pts ao longo de 1 min.

@export_range(1.0, 100.0, 1.0) var psychosis_reduction_points: float = 20.0
@export_range(1.0, 300.0, 1.0) var psychosis_reduction_duration_seconds: float = 60.0


func _init() -> void:
	max_charges = 3
	super._init()
	item_id = &"calmative_medicine"
	display_name = "Remédio Calmante"
	short_label = "Calmante"
	description = "Reduz a psicose em 20 pontos gradualmente ao longo de 1 minuto."
	activation_mode = ActivationMode.HOLD
	hold_duration_seconds = 1.25
	cooldown_seconds = 300
	icon = null
	placeholder_text = "CALM"
	placeholder_color = Color(0.45, 0.86, 0.82, 1.0)


func _validate_custom_requirements(context: ItemUseContext) -> Dictionary:
	if context.is_in_water():
		return {
			"ok": false,
			"reason": "Calmante: não pode ser consumido dentro da água.",
		}
	return {"ok": true, "reason": ""}


func _apply_effect(context: ItemUseContext) -> Dictionary:
	if context == null or context.effects_target == null or not context.effects_target.has_method(&"apply_calmative_effect"):
		return {"ok": false, "message": "Controlador de efeitos indisponível."}
	context.effects_target.call(
		&"apply_calmative_effect",
		psychosis_reduction_points,
		psychosis_reduction_duration_seconds
	)
	return {
		"ok": true,
		"message": "Calmante ingerido: -%.0f psicose ao longo de %.0fs." % [
			psychosis_reduction_points,
			psychosis_reduction_duration_seconds,
		],
	}
