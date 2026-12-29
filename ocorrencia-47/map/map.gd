class_name MapController
extends Node3D
## Coordenador espacial, seed do mundo, geração do fundo do mar e referências de navegação.

signal world_generated(seed_value: int, summary: Dictionary)

const SEED_RANDOMIZER := preload("res://map/world_seed_randomizer.gd")
const LANDMARK_REGISTRY_SCRIPT := preload("res://map/landmarks/map_landmark_registry.gd")
const WRECK_SPAWNER_SCRIPT := preload("res://map/wrecks/wreck_spawner.gd")

@export var world_seed: int = 47
@export var randomize_seed_on_start: bool = true
@export var operational_radius: float = 280.0
@export var island_scene: PackedScene = preload("res://map/island/island.tscn")

@onready var ocean: Ocean = $Ocean as Ocean
@onready var islands_root: Node3D = $Islands as Node3D
@onready var dock_hub: DockHub = get_node_or_null(NodePath("DockHub")) as DockHub
@onready var landmark_registry: MapLandmarkRegistry = get_node_or_null(NodePath("LandmarkRegistry")) as MapLandmarkRegistry
@onready var wreck_spawner: WreckSpawner = get_node_or_null(NodePath("WreckSpawner")) as WreckSpawner

var _last_summary: Dictionary = {}


func _ready() -> void:
	if ocean != null and ocean.seabed_node != null and not ocean.seabed_node.seabed_ready.is_connected(_on_seabed_ready):
		ocean.seabed_node.seabed_ready.connect(_on_seabed_ready)
	if randomize_seed_on_start:
		world_seed = SEED_RANDOMIZER.generate_run_seed()
	generate_world(world_seed)


func _on_seabed_ready() -> void:
	if dock_hub != null and ocean != null:
		dock_hub.sync_pilings_to_seabed(ocean)
	if landmark_registry != null and ocean != null:
		landmark_registry.sync_heights_to_seabed(ocean)
	if wreck_spawner != null and ocean != null:
		wreck_spawner.sync_heights_to_seabed()


func generate_world(seed_value: int = -1) -> Dictionary:
	if seed_value >= 0:
		world_seed = seed_value
	if ocean == null:
		return {}

	_last_summary = ocean.generate_seabed(world_seed, operational_radius, Vector3.ZERO)
	_sync_island_nodes()
	_ensure_module3_nodes()
	var island_nodes: Array[Island] = get_island_nodes()
	if landmark_registry != null:
		landmark_registry.rebuild_from_map(world_seed, ocean, dock_hub, island_nodes, operational_radius)
	if wreck_spawner != null:
		wreck_spawner.generate_wrecks(
			world_seed,
			ocean,
			dock_hub,
			island_nodes,
			landmark_registry,
			operational_radius,
			_resolve_tether_max_length()
		)
	_log_generation_summary()
	world_generated.emit(world_seed, _last_summary)
	return _last_summary


func _ensure_module3_nodes() -> void:
	if landmark_registry == null or not is_instance_valid(landmark_registry):
		landmark_registry = get_node_or_null(NodePath("LandmarkRegistry")) as MapLandmarkRegistry
		if landmark_registry == null:
			landmark_registry = LANDMARK_REGISTRY_SCRIPT.new() as MapLandmarkRegistry
			landmark_registry.name = "LandmarkRegistry"
			add_child(landmark_registry)
	if wreck_spawner == null or not is_instance_valid(wreck_spawner):
		wreck_spawner = get_node_or_null(NodePath("WreckSpawner")) as WreckSpawner
		if wreck_spawner == null:
			wreck_spawner = WRECK_SPAWNER_SCRIPT.new() as WreckSpawner
			wreck_spawner.name = "WreckSpawner"
			add_child(wreck_spawner)


func _resolve_tether_max_length() -> float:
	if is_inside_tree():
		var boat_node: Boat = get_tree().get_first_node_in_group(&"boat") as Boat
		if boat_node != null and boat_node.has_method(&"get_tether_reel"):
			var reel: TetherReel = boat_node.get_tether_reel()
			if reel != null:
				return reel.max_length
	return 25.0


func _sync_island_nodes() -> void:
	if islands_root == null or ocean == null or ocean.seabed_node == null:
		return
	for child: Node in islands_root.get_children():
		islands_root.remove_child(child)
		child.queue_free()

	var calm_zones: Array[Vector4] = []
	var list: Array[Dictionary] = ocean.seabed_node.get_islands_data()
	for data: Dictionary in list:
		var island_node: Island = island_scene.instantiate() as Island if island_scene != null else Island.new()
		if island_node == null:
			continue
		islands_root.add_child(island_node)
		island_node.configure_from_data(data)
		var pos: Vector3 = island_node.position
		var r_coast: float = island_node.coast_radius
		calm_zones.append(Vector4(pos.x, pos.z, r_coast + 4.0, r_coast + 32.0))

	if dock_hub != null and is_instance_valid(dock_hub):
		calm_zones.append(dock_hub.get_calm_zone_vector())
		dock_hub.sync_pilings_to_seabed(ocean)

	if ocean.has_method(&"set_wave_calm_zones"):
		ocean.set_wave_calm_zones(calm_zones)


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


func get_island_nodes() -> Array[Island]:
	var result: Array[Island] = []
	if islands_root == null:
		return result
	for child: Node in islands_root.get_children():
		if child is Island:
			result.append(child as Island)
	return result


func get_dock_hub() -> DockHub:
	return dock_hub


func get_landmark_registry() -> MapLandmarkRegistry:
	_ensure_module3_nodes()
	return landmark_registry


func get_wreck_spawner() -> WreckSpawner:
	_ensure_module3_nodes()
	return wreck_spawner


func regenerate_wrecks() -> int:
	_ensure_module3_nodes()
	if wreck_spawner == null:
		return 0
	var list: Array[WreckData] = wreck_spawner.regenerate_wrecks(true)
	return list.size()


func is_player_at_dock(target_player: Player = null) -> bool:
	return dock_hub != null and is_instance_valid(dock_hub) and dock_hub.is_player_at_dock(target_player)


func is_inside_operational_area(world_pos: Vector3) -> bool:
	var xz := Vector2(world_pos.x, world_pos.z)
	return xz.length_squared() <= operational_radius * operational_radius
