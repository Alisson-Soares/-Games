class_name BasicFlashlightItem
extends ContinuousItem
## Lanterna Básica: consumo contínuo, bateria infinita, feixe estreito até 15m (água, chuva ou noite).

@export_range(1.0, 40.0, 0.5) var beam_range_meters: float = 15.0
@export_range(5.0, 45.0, 0.5) var beam_spot_angle_deg: float = 17.0
@export_range(0.5, 4.0, 0.05) var beam_spot_attenuation: float = 1.65
@export_range(0.5, 25.0, 0.25) var beam_energy: float = 8.5
@export var beam_color: Color = Color(1.0, 0.95, 0.84, 1.0)


func _init() -> void:
	super._init()
	item_id = &"basic_flashlight"
	display_name_key = "items.basic_flashlight.display_name"
	short_label_key = "items.basic_flashlight.short_label"
	description_key = "items.basic_flashlight.description"
	placeholder_text_key = "items.basic_flashlight.placeholder"
	display_name = LocalizationManager.t(display_name_key, {}, "Lanterna Básica")
	short_label = LocalizationManager.t(short_label_key, {}, "Lanterna")
	description = LocalizationManager.t(description_key, {}, "Ilumina debaixo d'água até 15m com feixe estreito e bateria infinita.")
	activation_mode = ActivationMode.CLICK
	icon = ItemBase.load_icon_safe("res://items/assets/icone_lanterna_basica.png")
	placeholder_text = LocalizationManager.t(placeholder_text_key, {}, "LANT")
	placeholder_color = Color(0.96, 0.72, 0.30, 1.0)


func _validate_custom_requirements(context: ItemUseContext) -> Dictionary:
	if context.is_underwater() or context.is_raining() or context.is_night():
		return {"ok": true, "reason": ""}
	return {
		"ok": false,
		"reason": LocalizationManager.t("items.basic_flashlight.requirement_failed"),
	}


func get_light_config() -> Dictionary:
	return {
		"range": beam_range_meters,
		"angle_deg": beam_spot_angle_deg,
		"angle_attenuation": beam_spot_attenuation,
		"energy": beam_energy,
		"color": beam_color,
	}


func _on_turned_on(context: ItemUseContext) -> void:
	if context != null and context.effects_target != null and context.effects_target.has_method(&"set_flashlight_state"):
		context.effects_target.call(&"set_flashlight_state", true, get_light_config())


func _on_turned_off(context: ItemUseContext, _reason: String) -> void:
	if context != null and context.effects_target != null and context.effects_target.has_method(&"set_flashlight_state"):
		context.effects_target.call(&"set_flashlight_state", false, get_light_config())
