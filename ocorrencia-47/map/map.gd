class_name MapController
extends Node3D
## Coordenador espacial, seed do mundo, geração do fundo do mar e referências de navegação.

signal world_generated(seed_value: int, summary: Dictionary)

@export var world_seed: int = 47
@export var operational_radius: float = 280.0
@export var island_scene: PackedScene = preload("res://map/island/island.tscn")

@onready var ocean: Ocean = $Ocean as Ocean
@onready var islands_root: Node3D = $Islands as Node3D

var _last_summary: Dictionary = {}


func _ready() -> void:
	generate_world(world_seed)


func generate_world(seed_value: int = -1) -> Dictionary:
	if seed_value >= 0:
		world_seed = seed_value
	if ocean == null:
		return {}

	_last_summary = ocean.generate_seabed(world_seed, operational_radius, Vector3.ZERO)
	_sync_island_nodes()
	_log_generation_summary()
	world_generated.emit(world_seed, _last_summary)
	return _last_summary


func _sync_island_nodes() -> void:
	if islands_root == null or ocean == null or ocean.seabed_node == null:
		return
	for child: Node in islands_root.get_children():
		islands_root.remove_child(child)
		child.queue_free()

	var list: Array[Dictionary] = ocean.seabed_node.get_islands_data()
	for data: Dictionary in list:
		var island_node: Island = island_scene.instantiate() as Island if island_scene != null else Island.new()
		if island_node == null:
			continue
		islands_root.add_child(island_node)
		island_node.configure_from_data(data)


func _log_generation_summary() -> void:
	if _last_summary.is_empty():
		return
	var norm: Dictionary = _last_summary.get("normalized", {}) as Dictionary
	var meas: Dictionary = _last_summary.get("measured", {}) as Dictionary
	var raw: Dictionary = _last_summary.get("raw", {}) as Dictionary
	print(
		"[Map] Seed=%d | Raio=%.0fm | Bruto(%.1f/%.1f/%.1f) | Norm(%.1f%%/%.1f%%/%.1f%%) | Medido(%.1f%%/%.1f%%/%.1f%%) | Ilhas=%d | Fossas=%d" % [
			world_seed,
			operational_radius,
			float(raw.get("shallow", 0.0)),
			float(raw.get("oceanic", 0.0)),
			float(raw.get("abyssal", 0.0)),
			float(norm.get("shallow", 0.0)) * 100.0,
			float(norm.get("oceanic", 0.0)) * 100.0,
			float(norm.get("abyssal", 0.0)) * 100.0,
			float(meas.get("shallow", 0.0)) * 100.0,
			float(meas.get("oceanic", 0.0)) * 100.0,
			float(meas.get("abyssal", 0.0)) * 100.0,
			int(_last_summary.get("island_count", 0)),
			int(_last_summary.get("abyssal_feature_count", 0)),
		]
	)


func get_world_seed() -> int:
	return world_seed


func get_biome_proportions() -> Dictionary:
	return _last_summary.duplicate(true)


func get_seabed_info_at(x: float, z: float) -> Dictionary:
	if ocean == null:
		return {}
	return ocean.get_seabed_info_at(x, z)


func get_islands_data() -> Array[Dictionary]:
	if ocean == null or ocean.seabed_node == null:
		return []
	return ocean.seabed_node.get_islands_data()


func is_inside_operational_area(world_pos: Vector3) -> bool:
	var xz := Vector2(world_pos.x, world_pos.z)
	return xz.length_squared() <= operational_radius * operational_radius
