class_name WreckSite
extends Node3D
## Placeholder modular low poly de destroço ("estado das coisas"), sem túneis nem cavidades fechadas.

var wreck_data: WreckData = null

var _visual_root: Node3D = null
var _collision_body: StaticBody3D = null
var _collision_shapes: Array[CollisionShape3D] = []
var _ocean: Ocean = null
var _is_surface: bool = false
var _is_active: bool = false


func configure(p_data: WreckData, target_ocean: Ocean) -> void:
	wreck_data = p_data
	_ocean = target_ocean
	_is_surface = p_data != null and (
		p_data.wreck_kind == WreckData.WreckKind.DRIFT_SURFACE
		or (p_data.wreck_kind == WreckData.WreckKind.AMBIENT_DEBRIS and p_data.depth <= 0.1)
	)
	name = "WreckSite_%s" % String(p_data.wreck_id if p_data != null else &"unknown")
	if p_data != null:
		position = p_data.position

	_clear_children()
	_collision_shapes.clear()

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_collision_body = StaticBody3D.new()
	_collision_body.name = "CollisionBody"
	_collision_body.collision_layer = 1
	_collision_body.collision_mask = 0
	add_child(_collision_body)

	var rng := RandomNumberGenerator.new()
	rng.seed = int((absi(p_data.props_seed if p_data != null else 1) * 1664525 + 1013904223) & 0x7FFFFFFF)
	var kind: WreckData.WreckKind = p_data.wreck_kind if p_data != null else WreckData.WreckKind.SHALLOW_WRECK

	match kind:
		WreckData.WreckKind.DRIFT_SURFACE:
			_build_surface_drift(rng)
		WreckData.WreckKind.SHALLOW_WRECK:
			_build_shallow_wreck(rng)
		WreckData.WreckKind.DEEP_WRECK:
			_build_deep_wreck(rng)
		_:
			_build_ambient_debris(rng)

	set_streamed_active(false)


func _process(delta: float) -> void:
	if not _is_active or not _is_surface or _ocean == null or not is_instance_valid(_ocean):
		return
	var wave_y: float = _ocean.get_wave_height(global_position)
	global_position.y = lerpf(global_position.y, wave_y, clampf(delta * 5.0, 0.0, 1.0))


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


func set_streamed_active(active: bool) -> void:
	_is_active = active
	visible = active
	set_process(active and _is_surface)
	if _collision_body != null and is_instance_valid(_collision_body):
		_collision_body.collision_layer = 1 if active else 0
	for col: CollisionShape3D in _collision_shapes:
		if is_instance_valid(col):
			col.disabled = not active


func is_streamed_active() -> bool:
	return _is_active


func _clear_children() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()


func _make_mat(col: Color, rough: float = 0.85, metal: float = 0.10) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = rough
	mat.metallic = metal
	return mat


func _add_solid_box(
	node_name: String,
	size: Vector3,
	pos: Vector3,
	rot: Vector3,
	mat: Material,
	with_collision: bool = true
) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	_visual_root.add_child(mi)

	if with_collision:
		var col := CollisionShape3D.new()
		col.name = "%s_Col" % node_name
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		col.position = pos
		col.rotation = rot
		_collision_body.add_child(col)
		_collision_shapes.append(col)


func _build_surface_drift(rng: RandomNumberGenerator) -> void:
	var wood_mat: StandardMaterial3D = _make_mat(Color(0.27, 0.21, 0.16, 1.0), 0.90, 0.05)
	var buoy_mat: StandardMaterial3D = _make_mat(Color(0.62, 0.28, 0.16, 1.0), 0.80, 0.10)
	var slick_mat := StandardMaterial3D.new()
	slick_mat.albedo_color = Color(0.03, 0.04, 0.05, 0.58)
	slick_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	slick_mat.roughness = 0.28

	var yaw: float = rng.randf_range(0.0, TAU)
	_add_solid_box("HullFragment", Vector3(2.8, 0.42, 1.15), Vector3(-0.7, 0.04, 0.3), Vector3(0.12, yaw, -0.18), wood_mat, true)
	_add_solid_box("LoosePlank", Vector3(1.8, 0.10, 0.38), Vector3(1.5, 0.02, -0.8), Vector3(0.04, yaw + 0.7, 0.05), wood_mat, false)

	var buoy := MeshInstance3D.new()
	buoy.name = "TornBuoy"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.28
	torus.outer_radius = 0.46
	torus.rings = 8
	torus.ring_segments = 6
	buoy.mesh = torus
	buoy.position = Vector3(1.1, 0.08, 1.2)
	buoy.rotation = Vector3(0.14, yaw + 0.4, -0.10)
	buoy.material_override = buoy_mat
	_visual_root.add_child(buoy)

	var slick := MeshInstance3D.new()
	slick.name = "OilSlick"
	var disc := CylinderMesh.new()
	disc.top_radius = 2.6
	disc.bottom_radius = 2.6
	disc.height = 0.02
	disc.radial_segments = 10
	slick.mesh = disc
	slick.position = Vector3(0.0, -0.02, 0.0)
	slick.material_override = slick_mat
	_visual_root.add_child(slick)


func _build_shallow_wreck(rng: RandomNumberGenerator) -> void:
	var hull_mat: StandardMaterial3D = _make_mat(Color(0.24, 0.22, 0.20, 1.0), 0.90, 0.18)
	var crate_mat: StandardMaterial3D = _make_mat(Color(0.32, 0.26, 0.19, 1.0), 0.88, 0.08)
	var paint_mat: StandardMaterial3D = _make_mat(Color(0.46, 0.25, 0.18, 1.0), 0.82, 0.20)
	var yaw: float = rng.randf_range(0.0, TAU)

	# Casco sólido partido em duas seções externas (zero cavidades/túneis).
	_add_solid_box("SplitHullA", Vector3(3.4, 1.1, 1.65), Vector3(-1.3, 0.45, 0.2), Vector3(0.14, yaw, -0.22), hull_mat, true)
	_add_solid_box("SplitHullB", Vector3(2.2, 0.85, 1.35), Vector3(1.8, 0.34, -0.9), Vector3(-0.12, yaw + 0.52, 0.16), paint_mat, true)
	_add_solid_box("CargoCrate", Vector3(1.1, 0.72, 0.95), Vector3(0.6, 0.32, 1.5), Vector3(0.06, yaw - 0.4, 0.10), crate_mat, true)


func _build_deep_wreck(rng: RandomNumberGenerator) -> void:
	var steel_mat: StandardMaterial3D = _make_mat(Color(0.16, 0.19, 0.22, 1.0), 0.78, 0.52)
	var rust_mat: StandardMaterial3D = _make_mat(Color(0.28, 0.19, 0.15, 1.0), 0.92, 0.25)
	var yaw: float = rng.randf_range(0.0, TAU)

	_add_solid_box("ContainerHull", Vector3(4.2, 1.55, 1.9), Vector3(-1.1, 0.68, -0.2), Vector3(0.18, yaw, -0.24), steel_mat, true)
	_add_solid_box("BentBeam", Vector3(3.6, 0.28, 0.30), Vector3(1.9, 0.75, 1.1), Vector3(0.22, yaw + 0.6, -0.45), rust_mat, true)
	_add_solid_box("DeckPlate", Vector3(2.1, 0.22, 1.4), Vector3(0.9, 0.14, -1.7), Vector3(-0.10, yaw - 0.3, 0.12), rust_mat, false)


func _build_ambient_debris(rng: RandomNumberGenerator) -> void:
	var wood_mat: StandardMaterial3D = _make_mat(Color(0.25, 0.21, 0.17, 1.0), 0.90, 0.08)
	var metal_mat: StandardMaterial3D = _make_mat(Color(0.22, 0.25, 0.27, 1.0), 0.74, 0.42)
	var yaw: float = rng.randf_range(0.0, TAU)

	_add_solid_box("DebrisSlab", Vector3(1.9, 0.24, 0.85), Vector3(-0.3, 0.10, 0.2), Vector3(0.08, yaw, -0.10), wood_mat, true)
	_add_solid_box("DebrisBox", Vector3(0.85, 0.55, 0.72), Vector3(1.0, 0.26, -0.6), Vector3(-0.05, yaw + 0.8, 0.09), metal_mat, true)
