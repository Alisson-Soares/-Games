class_name OceanSeabedNode
extends Node
## Módulo FSM do oceano responsável pela geração procedural determinística do fundo e consulta dos 3 biomas.

signal seabed_generated(seed_value: int, summary: Dictionary)
signal seabed_ready

@export var seabed_terrain_path: NodePath = NodePath("../../SeabedTerrain")
@export var world_seed: int = 47
@export var operational_radius: float = 280.0
@export var min_navigable_channel_depth: float = 4.5

var raw_proportions: Dictionary = {}
var normalized_proportions: Dictionary = {}
var measured_proportions: Dictionary = {}
var islands_data: Array[Dictionary] = []
var abyssal_features_data: Array[Dictionary] = []

var _terrain: SeabedChunkTerrain = null
var _initialized: bool = false


func _ready() -> void:
	_resolve_terrain()
	call_deferred(&"_ensure_initialized")


func _ensure_initialized() -> void:
	if _initialized:
		return
	generate(world_seed, operational_radius, Vector3.ZERO)


func _resolve_terrain() -> SeabedChunkTerrain:
	if _terrain == null:
		_terrain = get_node_or_null(seabed_terrain_path) as SeabedChunkTerrain
		if _terrain != null and not _terrain.terrain_ready.is_connected(_on_terrain_ready):
			_terrain.terrain_ready.connect(_on_terrain_ready)
	return _terrain


func _on_terrain_ready() -> void:
	seabed_ready.emit()


func generate(seed_value: int, radius: float = -1.0, start_pos: Vector3 = Vector3.ZERO) -> Dictionary:
	_initialized = true
	world_seed = seed_value
	if radius > 0.0:
		operational_radius = radius

	var terrain: SeabedChunkTerrain = _resolve_terrain()
	if terrain == null:
		return {}

	terrain.configure_seabed(world_seed, operational_radius, min_navigable_channel_depth, start_pos)
	var gen: SeabedTerrainGen = terrain.get_seabed_generator()
	if gen == null:
		return {}

	var summary: Dictionary = gen.get_proportions_summary()
	raw_proportions = (summary.get("raw", {}) as Dictionary).duplicate()
	normalized_proportions = (summary.get("normalized", {}) as Dictionary).duplicate()
	measured_proportions = (summary.get("measured", {}) as Dictionary).duplicate()
	islands_data = gen.islands_data.duplicate(true)
	abyssal_features_data = gen.abyssal_features_data.duplicate(true)

	seabed_generated.emit(world_seed, summary)
	return summary


func get_seabed_terrain() -> SeabedChunkTerrain:
	return _resolve_terrain()


func sync_water_lights(
	count: int,
	pos_range: PackedVector4Array,
	dir_type: PackedVector4Array,
	refract_depth: PackedVector4Array,
	angles_curve: PackedVector4Array,
	color_energy: PackedVector4Array,
	entry_radius: PackedVector4Array,
	water_level_y: float,
	underwater_blend: float
) -> void:
	var terrain: SeabedChunkTerrain = _resolve_terrain()
	if terrain == null:
		return
	var mat: ShaderMaterial = terrain.get_runtime_seabed_material()
	if mat == null:
		return
	mat.set_shader_parameter(&"water_light_count", count)
	mat.set_shader_parameter(&"water_light_pos_range", pos_range)
	mat.set_shader_parameter(&"water_light_dir_type", dir_type)
	mat.set_shader_parameter(&"water_light_refract_depth", refract_depth)
	mat.set_shader_parameter(&"water_light_angles_curve", angles_curve)
	mat.set_shader_parameter(&"water_light_color_energy", color_energy)
	mat.set_shader_parameter(&"water_light_entry_radius", entry_radius)
	mat.set_shader_parameter(&"water_level_y", water_level_y)
	mat.set_shader_parameter(&"camera_underwater_blend", underwater_blend)


func is_terrain_ready() -> bool:
	var terrain: SeabedChunkTerrain = _resolve_terrain()
	return terrain != null and terrain.terrain_is_ready


func get_height_at(x: float, z: float) -> float:
	var terrain: SeabedChunkTerrain = _resolve_terrain()
	if terrain == null:
		return -10.0
	var gen: SeabedTerrainGen = terrain.get_seabed_generator()
	if gen == null:
		return -10.0
	if terrain.terrain_is_ready:
		return terrain.terrain_height_at(Vector3(x, 0.0, z))
	return gen.height_at(x, z)


func get_depth_at(x: float, z: float) -> float:
	return maxf(-get_height_at(x, z), 0.0)


func get_biome_at(x: float, z: float) -> SeabedBiomes.PrimaryBiome:
	var info: Dictionary = get_seabed_info_at(x, z)
	return int(info.get("biome", SeabedBiomes.PrimaryBiome.SHALLOW)) as SeabedBiomes.PrimaryBiome


func get_biome_name_at(x: float, z: float) -> String:
	var info: Dictionary = get_seabed_info_at(x, z)
	return str(info.get("biome_name", LocalizationManager.t("biomes.shallow")))


func get_seabed_info_at(x: float, z: float) -> Dictionary:
	var terrain: SeabedChunkTerrain = _resolve_terrain()
	if terrain == null:
		return {}
	var gen: SeabedTerrainGen = terrain.get_seabed_generator()
	if gen == null:
		return {}
	var info: Dictionary = gen.query_point(x, z)
	if terrain.terrain_is_ready:
		var sampled_y: float = terrain.terrain_height_at(Vector3(x, 0.0, z))
		info["height"] = sampled_y
		info["depth"] = maxf(-sampled_y, 0.0)
	return info


func get_proportions_summary() -> Dictionary:
	var terrain: SeabedChunkTerrain = _resolve_terrain()
	if terrain != null and terrain.get_seabed_generator() != null:
		return terrain.get_seabed_generator().get_proportions_summary()
	return {
		"seed": world_seed,
		"operational_radius": operational_radius,
		"raw": raw_proportions,
		"normalized": normalized_proportions,
		"measured": measured_proportions,
	}


func get_islands_data() -> Array[Dictionary]:
	return islands_data.duplicate(true)


func get_abyssal_features_data() -> Array[Dictionary]:
	return abyssal_features_data.duplicate(true)


func is_navigable_for_boat(x: float, z: float, min_depth: float = 1.8) -> bool:
	var dist_sq: float = x * x + z * z
	if dist_sq > operational_radius * operational_radius:
		return false
	return get_height_at(x, z) <= -min_depth
