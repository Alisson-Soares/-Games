class_name Boat
extends Node3D
## Embarcação de resgate modular: flutuação nas ondas, troca de visual e reconstrução de colisão.

@export var ocean: Ocean = null
@export var waterline_offset: float = 0.08
@export var heave_smoothing: float = 6.0
@export var tilt_smoothing: float = 4.5
@export var tilt_response: float = 0.85
@export var max_tilt_degrees: float = 22.0

@onready var visual_root: Node3D = $VisualRoot as Node3D
@onready var collision_body: BoatCollisionRig = $CollisionBody as BoatCollisionRig
@onready var buoyancy_points: Node3D = $BuoyancyPoints as Node3D
@onready var bow_point: Marker3D = $BuoyancyPoints/BowPoint as Marker3D
@onready var stern_point: Marker3D = $BuoyancyPoints/SternPoint as Marker3D
@onready var port_point: Marker3D = $BuoyancyPoints/PortPoint as Marker3D
@onready var starboard_point: Marker3D = $BuoyancyPoints/StarboardPoint as Marker3D


func _ready() -> void:
	if ocean == null:
		ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean


func _physics_process(delta: float) -> void:
	if ocean == null:
		ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean
	if ocean == null:
		return
	if bow_point == null or stern_point == null or port_point == null or starboard_point == null:
		return

	var yaw_basis := Basis(Vector3.UP, rotation.y)
	var base_xz := Vector3(global_position.x, 0.0, global_position.z)

	var h_bow: float = ocean.get_wave_height(base_xz + yaw_basis * bow_point.position)
	var h_stern: float = ocean.get_wave_height(base_xz + yaw_basis * stern_point.position)
	var h_port: float = ocean.get_wave_height(base_xz + yaw_basis * port_point.position)
	var h_starboard: float = ocean.get_wave_height(base_xz + yaw_basis * starboard_point.position)

	var target_y: float = (h_bow + h_stern + h_port + h_starboard) * 0.25 + waterline_offset

	var dist_x: float = maxf(absf(stern_point.position.x - bow_point.position.x), 0.1)
	var dist_z: float = maxf(absf(starboard_point.position.z - port_point.position.z), 0.1)
	var max_tilt_rad: float = deg_to_rad(max_tilt_degrees)

	var target_rot_z: float = clampf(atan((h_stern - h_bow) / dist_x) * tilt_response, -max_tilt_rad, max_tilt_rad)
	var target_rot_x: float = clampf(atan((h_port - h_starboard) / dist_z) * tilt_response, -max_tilt_rad, max_tilt_rad)

	var heave_alpha: float = 1.0 - exp(-heave_smoothing * delta)
	var tilt_alpha: float = 1.0 - exp(-tilt_smoothing * delta)

	global_position.y = lerpf(global_position.y, target_y, heave_alpha)
	rotation.x = lerp_angle(rotation.x, target_rot_x, tilt_alpha)
	rotation.z = lerp_angle(rotation.z, target_rot_z, tilt_alpha)


func set_ocean(target_ocean: Ocean) -> void:
	ocean = target_ocean


func rebuild_collisions() -> int:
	if collision_body == null:
		return 0
	return collision_body.rebuild_collision()


func swap_visual_scene(
	new_visual_scene: PackedScene,
	should_rebuild_collisions: bool = true,
	refit_buoyancy: bool = true
) -> Node3D:
	if visual_root == null or new_visual_scene == null:
		return null

	for child: Node in visual_root.get_children():
		visual_root.remove_child(child)
		child.queue_free()

	var instance: Node3D = new_visual_scene.instantiate() as Node3D
	if instance == null:
		return null

	visual_root.add_child(instance)

	if should_rebuild_collisions:
		rebuild_collisions()
	if refit_buoyancy:
		fit_buoyancy_points_to_visual()

	return instance


func fit_buoyancy_points_to_visual(margin_ratio: float = 0.8) -> void:
	if visual_root == null:
		return
	var bounds: AABB = _compute_visual_aabb_local()
	if bounds.size.length_squared() <= 0.0001:
		return

	var clamped_margin: float = clampf(margin_ratio, 0.2, 1.0)
	var center: Vector3 = bounds.get_center()
	var half_x: float = bounds.size.x * 0.5 * clamped_margin
	var half_z: float = bounds.size.z * 0.5 * clamped_margin

	if bow_point != null:
		bow_point.position = Vector3(center.x - half_x, 0.0, center.z)
	if stern_point != null:
		stern_point.position = Vector3(center.x + half_x, 0.0, center.z)
	if port_point != null:
		port_point.position = Vector3(center.x, 0.0, center.z - half_z)
	if starboard_point != null:
		starboard_point.position = Vector3(center.x, 0.0, center.z + half_z)


func _compute_visual_aabb_local() -> AABB:
	var combined := AABB()
	var has_bounds: bool = false
	var meshes: Array[MeshInstance3D] = []
	_collect_visual_meshes(visual_root, meshes)

	var boat_inv: Transform3D = global_transform.affine_inverse() if is_inside_tree() else Transform3D.IDENTITY
	for mesh_instance: MeshInstance3D in meshes:
		if mesh_instance.mesh == null:
			continue
		var local_aabb: AABB = mesh_instance.mesh.get_aabb()
		var to_boat: Transform3D = (
			boat_inv * mesh_instance.global_transform
			if is_inside_tree() and mesh_instance.is_inside_tree()
			else _transform_to_boat(mesh_instance)
		)
		var transformed_aabb: AABB = to_boat * local_aabb
		if not has_bounds:
			combined = transformed_aabb
			has_bounds = true
		else:
			combined = combined.merge(transformed_aabb)

	return combined


func _collect_visual_meshes(root: Node, out_meshes: Array[MeshInstance3D]) -> void:
	if root is MeshInstance3D:
		out_meshes.append(root as MeshInstance3D)
	for child: Node in root.get_children():
		_collect_visual_meshes(child, out_meshes)


func _transform_to_boat(node: Node3D) -> Transform3D:
	var result: Transform3D = Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != self:
		if current is Node3D:
			result = (current as Node3D).transform * result
		current = current.get_parent()
	return result
