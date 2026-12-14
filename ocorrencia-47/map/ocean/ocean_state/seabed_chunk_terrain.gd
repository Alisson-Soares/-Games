@tool
class_name SeabedChunkTerrain
extends ChunkTerrain
## Especialização de ChunkTerrain para o fundo do mar e ilhas costeiras de Ocorrência 47.

const SEABED_MATERIAL: ShaderMaterial = preload("res://map/ocean/seabed_material.tres")

@export var operational_radius: float = 280.0
@export var min_navigable_channel_depth: float = 4.5

var _seabed_gen: SeabedTerrainGen = null


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	collision_layer = 1
	collision_mask = 0
	haze_enabled = false
	grass_lift_enabled = false
	snow_lift_enabled = false
	enable_occlusion_culling = false


func configure_seabed(
	seed_value: int,
	radius: float,
	min_channel_depth: float,
	around: Vector3 = Vector3.ZERO
) -> void:
	forced_seed = seed_value
	operational_radius = maxf(radius, 120.0)
	min_navigable_channel_depth = maxf(min_channel_depth, 1.5)
	setup_procedural(seed_value, around, false)


func setup_procedural(seed_value: int, around: Vector3 = Vector3.ZERO, _find_plain: bool = false) -> void:
	preview_clear()
	forced_seed = seed_value

	var active_biomes: SeabedBiomes = _biomes() as SeabedBiomes
	var gen := SeabedTerrainGen.new()
	gen.name = "SeabedTerrainGen"
	gen.gen_seed = seed_value
	gen.operational_radius = operational_radius
	gen.min_navigable_channel_depth = min_navigable_channel_depth
	gen.flat = flat_ground
	add_child(gen)
	gen.begin_sampling(active_biomes)

	_gen = gen
	_seabed_gen = gen
	_y_lo = -140.0
	_y_hi = 45.0
	keep_radius = 240.0
	ready_ring = 2
	ready_view = 192.0

	if surface_material == null:
		surface_material = SEABED_MATERIAL
	_setup_materials(_get_material())
	_cam = _active_camera()

	var in_game: bool = not Engine.is_editor_hint()
	await _build_around(around, in_game)
	if not is_inside_tree() or _gen != gen:
		return
	if in_game:
		set_collision_streaming(true)
	terrain_is_ready = true
	terrain_ready.emit()


func world_height() -> float:
	return SeabedTerrainGen.ABYSSAL_MAX_DEPTH


func stop_generation() -> void:
	super.stop_generation()
	_seabed_gen = null


func get_seabed_generator() -> SeabedTerrainGen:
	return _seabed_gen


func get_runtime_seabed_material() -> ShaderMaterial:
	return _mat as ShaderMaterial


func _biomes() -> TerrainBiomes:
	if not (biomes is SeabedBiomes):
		biomes = SeabedBiomes.new()
	(biomes as SeabedBiomes).ensure_default_definitions()
	return biomes


func _setup_materials(base: Material) -> void:
	if base is ShaderMaterial:
		_mat = base.duplicate()
		_push_biomes()
	else:
		_mat = base


func _push_biomes() -> void:
	if biomes == null:
		return
	if _mat is ShaderMaterial:
		biomes.apply_to_material(_mat as ShaderMaterial, world_height())


func _biome_colour(_b: TerrainBiomes, wp: Vector2, _edge: int) -> Color:
	if _seabed_gen == null:
		return Color(1.0, 0.0, 0.0, 0.0)
	return _seabed_gen.biome_weights_color_at(wp.x, wp.y)
