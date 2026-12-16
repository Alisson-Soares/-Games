@tool
class_name SeabedBiomes
extends TerrainBiomes
## Fonte única de verdade dos 3 biomas marinhos principais e parâmetros visuais do fundo do mar.

enum PrimaryBiome {
	LAND = 0,
	SHALLOW = 1,
	OCEANIC = 2,
	ABYSSAL = 3,
}

enum ShallowTransitionType {
	CONTINUOUS = 0,
	STEEP = 1,
}

@export var definitions: Array[SeabedBiomeDefinition] = []

@export_group("Seabed Colors")
@export var color_land_top: Color = Color(0.19, 0.22, 0.20, 1.0)
@export var color_land_cliff: Color = Color(0.14, 0.16, 0.18, 1.0)
@export var color_shore_wet: Color = Color(0.11, 0.13, 0.14, 1.0)
@export var color_shallow: Color = Color(0.30, 0.32, 0.29, 1.0)
@export var color_shallow_deep: Color = Color(0.17, 0.23, 0.24, 1.0)
@export var color_oceanic: Color = Color(0.10, 0.15, 0.20, 1.0)
@export var color_oceanic_deep: Color = Color(0.055, 0.085, 0.13, 1.0)
@export var color_abyssal: Color = Color(0.025, 0.038, 0.058, 1.0)
@export var color_abyssal_core: Color = Color(0.008, 0.012, 0.022, 1.0)
@export var color_seabed_rock: Color = Color(0.09, 0.11, 0.13, 1.0)
@export_range(0.0, 1.0, 0.01) var slope_rock_threshold: float = 0.72
@export_range(0.02, 0.4, 0.01) var slope_rock_blend: float = 0.14
@export_range(0.0, 0.25, 0.005) var facet_variation: float = 0.06


func _init() -> void:
	ensure_default_definitions()


func ensure_default_definitions() -> void:
	if not definitions.is_empty():
		return
	definitions = [
		SeabedBiomeDefinition.create_preset(
			&"shallow",
			LocalizationManager.t("biomes.shallow"),
			0.0,
			15.0,
			20.0,
			50.0,
			color_shallow,
			color_shallow_deep,
			color_seabed_rock,
			0.18
		),
		SeabedBiomeDefinition.create_preset(
			&"oceanic",
			LocalizationManager.t("biomes.oceanic"),
			15.0,
			50.0,
			40.0,
			80.0,
			color_oceanic,
			color_oceanic_deep,
			color_seabed_rock,
			0.58
		),
		SeabedBiomeDefinition.create_preset(
			&"abyssal",
			LocalizationManager.t("biomes.abyssal"),
			50.0,
			125.0,
			5.0,
			15.0,
			color_abyssal,
			color_abyssal_core,
			color_seabed_rock,
			0.94
		),
	]


func get_definition(biome: PrimaryBiome) -> SeabedBiomeDefinition:
	ensure_default_definitions()
	var target_id: StringName = get_biome_id(biome)
	for def: SeabedBiomeDefinition in definitions:
		if def != null and def.biome_id == target_id:
			return def
	return null


static func get_biome_id(biome: PrimaryBiome) -> StringName:
	match biome:
		PrimaryBiome.LAND:
			return &"land"
		PrimaryBiome.SHALLOW:
			return &"shallow"
		PrimaryBiome.OCEANIC:
			return &"oceanic"
		PrimaryBiome.ABYSSAL:
			return &"abyssal"
		_:
			return &"unknown"


static func get_biome_display_name(biome: PrimaryBiome) -> String:
	match biome:
		PrimaryBiome.LAND:
			return LocalizationManager.t("biomes.land")
		PrimaryBiome.SHALLOW:
			return LocalizationManager.t("biomes.shallow")
		PrimaryBiome.OCEANIC:
			return LocalizationManager.t("biomes.oceanic")
		PrimaryBiome.ABYSSAL:
			return LocalizationManager.t("biomes.abyssal")
		_:
			return LocalizationManager.t("biomes.unknown")


func resolve_sub_biome_id(_primary: PrimaryBiome, _world_xz: Vector2, _depth_m: float) -> StringName:
	# Ponto de extensão futuro para subdivisões sem alterar a interface de consulta.
	return &""


func apply_to_material(mat: ShaderMaterial, _world_height: float) -> void:
	if mat == null:
		return
	mat.set_shader_parameter(&"color_land_top", color_land_top)
	mat.set_shader_parameter(&"color_land_cliff", color_land_cliff)
	mat.set_shader_parameter(&"color_shore_wet", color_shore_wet)
	mat.set_shader_parameter(&"color_shallow", color_shallow)
	mat.set_shader_parameter(&"color_shallow_deep", color_shallow_deep)
	mat.set_shader_parameter(&"color_oceanic", color_oceanic)
	mat.set_shader_parameter(&"color_oceanic_deep", color_oceanic_deep)
	mat.set_shader_parameter(&"color_abyssal", color_abyssal)
	mat.set_shader_parameter(&"color_abyssal_core", color_abyssal_core)
	mat.set_shader_parameter(&"color_seabed_rock", color_seabed_rock)
	mat.set_shader_parameter(&"slope_rock_threshold", slope_rock_threshold)
	mat.set_shader_parameter(&"slope_rock_blend", slope_rock_blend)
	mat.set_shader_parameter(&"facet_variation", facet_variation)
