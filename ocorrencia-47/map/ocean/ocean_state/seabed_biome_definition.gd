@tool
class_name SeabedBiomeDefinition
extends Resource
## Definição extensível de bioma (e futuros sub-biomas) do fundo do mar.

@export var biome_id: StringName = &""
@export var sub_biome_id: StringName = &""
@export var display_name: String = ""
@export var min_depth: float = 0.0
@export var max_depth: float = 15.0
@export var raw_weight_min: float = 20.0
@export var raw_weight_max: float = 50.0
@export var base_color: Color = Color(0.28, 0.31, 0.29, 1.0)
@export var deep_color: Color = Color(0.16, 0.21, 0.23, 1.0)
@export var slope_color: Color = Color(0.14, 0.16, 0.18, 1.0)
@export_range(0.0, 1.0, 0.01) var light_attenuation: float = 0.15
@export var sub_biomes: Array[Resource] = []


static func create_preset(
	p_id: StringName,
	p_name: String,
	p_min_depth: float,
	p_max_depth: float,
	p_weight_min: float,
	p_weight_max: float,
	p_base_color: Color,
	p_deep_color: Color,
	p_slope_color: Color,
	p_light_attenuation: float
) -> SeabedBiomeDefinition:
	var def := SeabedBiomeDefinition.new()
	def.biome_id = p_id
	def.display_name = p_name
	def.min_depth = p_min_depth
	def.max_depth = p_max_depth
	def.raw_weight_min = p_weight_min
	def.raw_weight_max = p_weight_max
	def.base_color = p_base_color
	def.deep_color = p_deep_color
	def.slope_color = p_slope_color
	def.light_attenuation = p_light_attenuation
	return def
