class_name BoatLightUpgradeData
extends Resource
## Classe base de dados desacoplada para futuras variações e upgrades de Farol e Sirene.

enum LightSlot {
	FAROL = 0,
	SIRENE = 1,
}

@export var upgrade_id: StringName = &""
@export var display_name: String = ""
@export var target_slot: LightSlot = LightSlot.FAROL

@export_group("Light Parameters")
@export_range(0.0, 50.0, 0.1) var light_energy: float = 7.0
@export_range(0.5, 200.0, 0.5) var light_range: float = 42.0
@export var light_color: Color = Color(1.0, 0.94, 0.80, 1.0)

@export_group("Optional Beam & Beacon Tuning")
@export_range(1.0, 120.0, 0.5) var spot_angle_degrees: float = 26.0
@export_range(0.0, 20.0, 0.1) var siren_rotation_speed_rad: float = 4.2
@export_range(0.0, 20.0, 0.1) var volumetric_fog_energy: float = 2.0


func is_valid() -> bool:
	return upgrade_id != &"" and light_energy >= 0.0 and light_range > 0.0


func to_dictionary() -> Dictionary:
	return {
		"upgrade_id": upgrade_id,
		"display_name": display_name,
		"target_slot": target_slot,
		"light_energy": light_energy,
		"light_range": light_range,
		"light_color": light_color,
		"spot_angle_degrees": spot_angle_degrees,
		"siren_rotation_speed_rad": siren_rotation_speed_rad,
		"volumetric_fog_energy": volumetric_fog_energy,
	}
