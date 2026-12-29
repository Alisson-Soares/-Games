class_name WreckSite
extends Node3D
## Local modular de destroços instanciando peças reais de madeira e metal (flutuantes ou submersas).

const WRECK_PIECE_INSTANCE_SCRIPT := preload("res://map/wrecks/wreck_piece_instance.gd")
const DEFAULT_CATALOG_PATH: String = "res://map/wrecks/catalog/default_wreck_catalog.tres"

var wreck_data: WreckData = null

var _pieces_root: Node3D = null
var _piece_instances: Array[WreckPieceInstance] = []
var _composition_summary: Dictionary = {}
var _catalog: WreckCatalog = null
var _ocean: Ocean = null
var _is_surface: bool = false
var _is_active: bool = false


func configure(p_data: WreckData, target_ocean: Ocean, target_catalog: WreckCatalog = null) -> void:
	wreck_data = p_data
	_ocean = target_ocean
	_catalog = target_catalog
	if _catalog == null and ResourceLoader.exists(DEFAULT_CATALOG_PATH):
		_catalog = load(DEFAULT_CATALOG_PATH) as WreckCatalog

	_is_surface = p_data != null and (
		p_data.wreck_kind == WreckData.WreckKind.DRIFT_SURFACE
		or (p_data.wreck_kind == WreckData.WreckKind.AMBIENT_DEBRIS and p_data.depth <= 0.1)
	)
	name = "WreckSite_%s" % String(p_data.wreck_id if p_data != null else &"unknown")
	if p_data != null:
		position = p_data.position

	_clear_children()
	_piece_instances.clear()
	_composition_summary.clear()

	_pieces_root = Node3D.new()
	_pieces_root.name = "PiecesRoot"
	add_child(_pieces_root)

	var site_seed: int = p_data.props_seed if p_data != null else 1
	var kind: WreckData.WreckKind = p_data.wreck_kind if p_data != null else WreckData.WreckKind.SHALLOW_WRECK
	var forced_count: int = p_data.forced_piece_count if p_data != null else 0

	var size_rng := RandomNumberGenerator.new()
	size_rng.seed = int((absi(site_seed) * 1664525 + 1013904223) & 0x7FFFFFFF)
	var piece_count: int = forced_count if forced_count > 0 else WreckSpawner.get_default_piece_count_for_kind(kind, size_rng)

	if _catalog != null:
		_composition_summary = WreckSpawner.roll_site_composition(_catalog, site_seed, piece_count, kind)
		var specs: Array = _composition_summary.get("pieces", []) as Array
		var site_xz := Vector2(
			p_data.position.x if p_data != null else position.x,
			p_data.position.z if p_data != null else position.z
		)
		for spec_var: Variant in specs:
			var spec: Dictionary = (spec_var as Dictionary).duplicate()
			var local_off: Vector2 = spec.get("local_offset_xz", Vector2.ZERO) as Vector2
			spec["anchor_xz"] = site_xz + local_off
			var inst: WreckPieceInstance = WRECK_PIECE_INSTANCE_SCRIPT.new() as WreckPieceInstance
			_pieces_root.add_child(inst)
			inst.configure(spec, _ocean)
			_piece_instances.append(inst)

	set_streamed_active(false)


func sync_height_to_seabed(target_ocean: Ocean) -> void:
	_ocean = target_ocean
	if _ocean == null or not is_instance_valid(_ocean) or wreck_data == null:
		return
	var world_p: Vector3 = global_position if is_inside_tree() else position
	var sb_y: float = _ocean.get_seabed_height(world_p)
	var sb_depth: float = maxf(-sb_y, 0.0)
	wreck_data.seabed_depth = sb_depth
	if _is_surface:
		var w_y: float = _ocean.get_wave_height(world_p)
		if is_inside_tree():
			global_position.y = w_y
		else:
			position.y = w_y
		wreck_data.position.y = w_y
		wreck_data.depth = 0.0
	else:
		if is_inside_tree():
			global_position.y = sb_y
		else:
			position.y = sb_y
		wreck_data.position.y = sb_y
		wreck_data.depth = sb_depth

	for inst: WreckPieceInstance in _piece_instances:
		if inst != null and is_instance_valid(inst):
			inst.snap_to_seabed(_ocean)


func set_streamed_active(active: bool) -> void:
	_is_active = active
	visible = active
	# Cada WreckPieceInstance flutuante gerencia seu próprio _physics_process apenas quando ativa.
	set_process(false)
	set_physics_process(false)
	for inst: WreckPieceInstance in _piece_instances:
		if inst != null and is_instance_valid(inst):
			inst.set_streamed_active(active)


func is_streamed_active() -> bool:
	return _is_active


func get_piece_instances() -> Array[WreckPieceInstance]:
	return _piece_instances.duplicate()


func get_debug_summary() -> Dictionary:
	var summary: Dictionary = _composition_summary.duplicate(true)
	summary["wreck_id"] = wreck_data.wreck_id if wreck_data != null else &""
	summary["wreck_kind"] = int(wreck_data.wreck_kind) if wreck_data != null else 0
	summary["is_active"] = _is_active
	summary["position"] = global_position if is_inside_tree() else position
	return summary


func _clear_children() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
