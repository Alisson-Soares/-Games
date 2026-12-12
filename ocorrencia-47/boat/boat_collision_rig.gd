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

		var shape: Shape3D = _build_shape_for_mesh(mesh_instance.mesh)
		if shape == null:
			continue

		var col_shape := CollisionShape3D.new()
		col_shape.name = _make_unique_name(AUTO_PREFIX + mesh_instance.name, used_names)
		col_shape.transform = _compute_relative_transform(mesh_instance, visual_root)
		col_shape.shape = shape
		add_child(col_shape)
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
	for mesh_instance: MeshInstance3D in meshes:
		if mesh_instance.mesh == null:
			continue
		if mesh_instance.name.to_lower().contains("cabine"):
			var local_aabb: AABB = mesh_instance.mesh.get_aabb()
			var rel_xform: Transform3D = _compute_relative_transform(mesh_instance, visual_root)
			var cabin_aabb: AABB = rel_xform * local_aabb
			for child: Node in cabin_body.get_children():
				if child is CollisionShape3D:
					var col: CollisionShape3D = child as CollisionShape3D
					var box := BoxShape3D.new()
					box.size = cabin_aabb.size + Vector3(0.02, 0.02, 0.03)
					col.shape = box
					col.transform = Transform3D(Basis.IDENTITY, cabin_aabb.get_center())
					break
			return


func _build_shape_for_mesh(mesh: Mesh) -> Shape3D:
	match collision_mode:
		CollisionMode.TRIMESH_PER_PART:
			return mesh.create_trimesh_shape()
		CollisionMode.CONVEX_PER_PART:
			return mesh.create_convex_shape(true, true)
		_:
			return null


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
	if is_inside_tree() and target.is_inside_tree():
		return global_transform.affine_inverse() * target.global_transform
	var xform_in_visual: Transform3D = _transform_up_to(target, visual_root)
	var visual_parent: Node = visual_root.get_parent()
	if visual_parent == get_parent():
		return transform.affine_inverse() * visual_root.transform * xform_in_visual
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
