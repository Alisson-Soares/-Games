@tool
class_name BoatCollisionRig
extends AnimatableBody3D
## Gerenciador modular de colisão do barco baseado na árvore visual atual.

const AUTO_PREFIX: String = "AutoCol_"

enum CollisionMode {
	TRIMESH_PER_PART,
	CONVEX_PER_PART,
	MANUAL_CUSTOM,
}

@export var visual_root_path: NodePath = NodePath("../VisualRoot")
@export var collision_mode: CollisionMode = CollisionMode.TRIMESH_PER_PART
@export var ignored_mesh_name_patterns: PackedStringArray = PackedStringArray([
	"sinal_radio",
	"sirene",
	"base_sirene",
	"farol",
	"helice",
	"base_helice",
	"carretel_corda",
	"manivela_dragagem",
	"indicador_motor_guincho",
	"volante",
	"manete",
	"base_manete",
	"botao_farol",
	"botao_sirene",
	"sensor_produnidade",
	"sensor_velocidade",
	"monitor_radio",
	"monitor_radar",
	"sensor_radar",
	"radar_display_placeholder",
	"radar_screen_mesh",
	"cube_001",
	"cube_002",
	"cube_005",
	"cube.001",
	"cube.002",
	"cube.005",
])
@export var auto_build_on_ready: bool = true

@export_tool_button("Rebuild Collision From Visual") var rebuild_action: Callable = rebuild_collision
@export_tool_button("Bake Auto Collisions To Scene") var bake_action: Callable = bake_auto_collisions_to_scene
@export_tool_button("Clear Auto Collisions") var clear_action: Callable = clear_auto_collisions


func _ready() -> void:
	sync_to_physics = false
	if auto_build_on_ready and collision_mode != CollisionMode.MANUAL_CUSTOM:
		rebuild_collision()


func clear_auto_collisions() -> void:
	var to_remove: Array[Node] = []
	for child: Node in get_children():
		if child is CollisionShape3D and child.name.begins_with(AUTO_PREFIX):
			to_remove.append(child)
	for child: Node in to_remove:
		remove_child(child)
		child.queue_free()


func rebuild_collision() -> int:
	if collision_mode == CollisionMode.MANUAL_CUSTOM:
		return get_collision_shapes().size()

	clear_auto_collisions()

	var visual_root: Node3D = get_node_or_null(visual_root_path) as Node3D
	if visual_root == null:
		return 0

	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(visual_root, meshes)

	var created_count: int = 0
	var used_names: Dictionary = {}
	for mesh_instance: MeshInstance3D in meshes:
		if mesh_instance.mesh == null:
			continue
		if _is_mesh_ignored(mesh_instance.name):
			continue

		var rel_xform: Transform3D = _compute_relative_transform(mesh_instance, visual_root)
		var shape: Shape3D = _build_shape_for_mesh(mesh_instance.mesh, rel_xform)
		if shape == null:
			continue

		var col_shape := CollisionShape3D.new()
		col_shape.name = _make_unique_name(AUTO_PREFIX + mesh_instance.name, used_names)
		col_shape.transform = Transform3D.IDENTITY
		col_shape.shape = shape
		add_child(col_shape)
		created_count += 1

		if mesh_instance.name.to_lower() == "cabine":
			var ramp_shape: Shape3D = _build_cabin_door_ramp_shape(mesh_instance.mesh, rel_xform)
			if ramp_shape != null:
				var ramp_col := CollisionShape3D.new()
				ramp_col.name = _make_unique_name(AUTO_PREFIX + "CabinDoorRamp", used_names)
				ramp_col.transform = Transform3D.IDENTITY
				ramp_col.shape = ramp_shape
				add_child(ramp_col)
				created_count += 1

	return created_count


func bake_auto_collisions_to_scene() -> void:
	if not Engine.is_editor_hint():
		return
	var scene_root: Node = get_tree().edited_scene_root
	if scene_root == null:
		return
	for child: Node in get_children():
		if child is CollisionShape3D and child.name.begins_with(AUTO_PREFIX):
			child.owner = scene_root


func get_collision_shapes() -> Array[CollisionShape3D]:
	var shapes: Array[CollisionShape3D] = []
	for child: Node in get_children():
		if child is CollisionShape3D:
			shapes.append(child as CollisionShape3D)
	return shapes


func fit_cabin_water_blocker(cabin_body: StaticBody3D) -> void:
	if cabin_body == null:
		return
	var visual_root: Node3D = get_node_or_null(visual_root_path) as Node3D
	if visual_root == null:
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(visual_root, meshes)
	var cabin_mesh: MeshInstance3D = null
	for mesh_instance: MeshInstance3D in meshes:
		if mesh_instance.mesh == null:
			continue
		var lower_name: String = mesh_instance.name.to_lower()
		if lower_name == "cabine":
			cabin_mesh = mesh_instance
			break
		if cabin_mesh == null and lower_name.contains("cabine"):
			cabin_mesh = mesh_instance
	if cabin_mesh == null:
		return

	var local_aabb: AABB = cabin_mesh.mesh.get_aabb()
	var rel_xform: Transform3D = _compute_relative_transform_to(cabin_mesh, cabin_body, visual_root)
	var cabin_aabb: AABB = rel_xform * local_aabb
	for child: Node in cabin_body.get_children():
		if child is CollisionShape3D:
			var col: CollisionShape3D = child as CollisionShape3D
			var box := BoxShape3D.new()
			box.size = cabin_aabb.size + Vector3(0.01, 0.01, 0.01)
			col.shape = box
			col.transform = Transform3D(Basis.IDENTITY, cabin_aabb.get_center())
			break


func _build_shape_for_mesh(mesh: Mesh, rel_xform: Transform3D) -> Shape3D:
	match collision_mode:
		CollisionMode.TRIMESH_PER_PART:
			var src_faces: PackedVector3Array = mesh.get_faces()
			if src_faces.is_empty():
				return null
			var transformed_faces := PackedVector3Array()
			transformed_faces.resize(src_faces.size())
			var flip_winding: bool = rel_xform.basis.determinant() < 0.0
			for i: int in range(0, src_faces.size(), 3):
				var v0: Vector3 = rel_xform * src_faces[i]
				var v1: Vector3 = rel_xform * src_faces[i + 1]
				var v2: Vector3 = rel_xform * src_faces[i + 2]
				transformed_faces[i] = v0
				if flip_winding:
					transformed_faces[i + 1] = v2
					transformed_faces[i + 2] = v1
				else:
					transformed_faces[i + 1] = v1
					transformed_faces[i + 2] = v2
			var concave := ConcavePolygonShape3D.new()
			concave.set_faces(transformed_faces)
			return concave
		CollisionMode.CONVEX_PER_PART:
			var base_convex: ConvexPolygonShape3D = mesh.create_convex_shape(true, true)
			if base_convex == null:
				return null
			var src_pts: PackedVector3Array = base_convex.points
			var dst_pts := PackedVector3Array()
			dst_pts.resize(src_pts.size())
			for i: int in range(src_pts.size()):
				dst_pts[i] = rel_xform * src_pts[i]
			base_convex.points = dst_pts
			return base_convex
		_:
			return null


func _build_cabin_door_ramp_shape(cabin_mesh: Mesh, rel_xform: Transform3D) -> Shape3D:
	if cabin_mesh == null:
		return null
	var cabin_aabb: AABB = rel_xform * cabin_mesh.get_aabb()
	var floor_y: float = cabin_aabb.position.y
	var min_x_search: float = cabin_aabb.get_center().x
	var max_x_search: float = cabin_aabb.end.x - 0.05

	var faces: PackedVector3Array = cabin_mesh.get_faces()
	var found_step: bool = false
	var step_x: float = cabin_aabb.end.x - 0.24
	var step_top_y: float = floor_y + 0.18

	for i: int in range(0, faces.size(), 3):
		var v0: Vector3 = rel_xform * faces[i]
		var v1: Vector3 = rel_xform * faces[i + 1]
		var v2: Vector3 = rel_xform * faces[i + 2]
		var face_n: Vector3 = (v1 - v0).cross(v2 - v0)
		if face_n.length_squared() <= 0.000001:
			continue
		face_n = face_n.normalized()
		if absf(face_n.x) < 0.75:
			continue

		var avg_x: float = (v0.x + v1.x + v2.x) / 3.0
		if avg_x < min_x_search or avg_x > max_x_search:
			continue

		var min_y: float = minf(v0.y, minf(v1.y, v2.y))
		var max_y: float = maxf(v0.y, maxf(v1.y, v2.y))
		if min_y <= floor_y + 0.06 and max_y > floor_y + 0.04 and max_y <= floor_y + 0.50:
			if not found_step or max_y > step_top_y:
				found_step = true
				step_x = avg_x
				step_top_y = max_y

	if not found_step:
		return null

	var step_height: float = step_top_y - floor_y
	if step_height <= 0.025:
		return null

	var ramp_len: float = clampf(step_height * 2.4, 0.22, 0.65)
	var x0: float = step_x - ramp_len
	var x1: float = step_x + ramp_len
	var y_bot: float = floor_y - 0.01
	var y_top: float = step_top_y + 0.005
	var z_margin: float = maxf(cabin_aabb.size.z * 0.08, 0.14)
	var z0: float = cabin_aabb.position.z + z_margin
	var z1: float = cabin_aabb.end.z - z_margin
	if z1 <= z0:
		return null

	var wedge := ConvexPolygonShape3D.new()
	wedge.points = PackedVector3Array([
		Vector3(x0, y_bot, z0),
		Vector3(x0, y_bot, z1),
		Vector3(x1, y_bot, z0),
		Vector3(x1, y_bot, z1),
		Vector3(step_x, y_top, z0),
		Vector3(step_x, y_top, z1),
	])
	return wedge


func _is_mesh_ignored(mesh_name: String) -> bool:
	var lower_name: String = mesh_name.to_lower()
	for pattern: String in ignored_mesh_name_patterns:
		var clean_pattern: String = pattern.strip_edges().to_lower()
		if clean_pattern.is_empty():
			continue
		if lower_name == clean_pattern or lower_name.contains(clean_pattern):
			return true
	return false


func _collect_mesh_instances(root: Node, out_meshes: Array[MeshInstance3D]) -> void:
	if root is MeshInstance3D:
		out_meshes.append(root as MeshInstance3D)
	for child: Node in root.get_children():
		_collect_mesh_instances(child, out_meshes)


func _compute_relative_transform(target: Node3D, visual_root: Node3D) -> Transform3D:
	return _compute_relative_transform_to(target, self, visual_root)


func _compute_relative_transform_to(target: Node3D, reference_node: Node3D, visual_root: Node3D) -> Transform3D:
	if reference_node.is_inside_tree() and target.is_inside_tree():
		return reference_node.global_transform.affine_inverse() * target.global_transform
	var xform_in_visual: Transform3D = _transform_up_to(target, visual_root)
	var visual_parent: Node = visual_root.get_parent()
	if visual_parent == reference_node.get_parent():
		return reference_node.transform.affine_inverse() * visual_root.transform * xform_in_visual
	return visual_root.transform * xform_in_visual


func _transform_up_to(node: Node3D, stop_ancestor: Node3D) -> Transform3D:
	var result: Transform3D = Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != stop_ancestor:
		if current is Node3D:
			result = (current as Node3D).transform * result
		current = current.get_parent()
	return result


func _make_unique_name(base_name: String, used_names: Dictionary) -> String:
	var candidate: String = base_name
	var suffix: int = 2
	while used_names.has(candidate) or has_node(NodePath(candidate)):
		candidate = "%s_%d" % [base_name, suffix]
		suffix += 1
	used_names[candidate] = true
	return candidate
