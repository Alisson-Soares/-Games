class_name BoatBowWave
extends Area3D
## Colisão/área alinhada à proa do barco para detectar contato com a água e alimentar o rastro contínuo no oceano.

@export_group("Bow Wave Wake")
@export var wake_segment_spacing: float = 1.2
@export var wake_lifetime: float = 3.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	monitoring = false
	monitorable = false
	input_ray_pickable = false


func get_active_collision_shape() -> CollisionShape3D:
	var preferred: CollisionShape3D = get_node_or_null(NodePath("BowCollisionShape")) as CollisionShape3D
	if preferred != null and not preferred.disabled and preferred.shape != null:
		return preferred
	for child: Node in get_children():
		if child is CollisionShape3D:
			var col: CollisionShape3D = child as CollisionShape3D
			if not col.disabled and col.shape != null:
				return col
	return null


func fit_to_hull_aabb(hull_aabb: AABB, waterline_local_y: float) -> void:
	if hull_aabb.size.length_squared() <= 0.0001:
		return
	transform = Transform3D(
		Basis.IDENTITY,
		Vector3(hull_aabb.position.x + hull_aabb.size.x * 0.085, waterline_local_y + 0.04, hull_aabb.get_center().z)
	)
	var col_shape: CollisionShape3D = get_active_collision_shape()
	if col_shape != null and col_shape.shape is BoxShape3D:
		col_shape.transform = Transform3D.IDENTITY
		var box: BoxShape3D = col_shape.shape as BoxShape3D
		box.size = Vector3(
			clampf(hull_aabb.size.x * 0.16, 0.6, 3.2),
			clampf(hull_aabb.size.y * 0.70, 0.5, 2.4),
			clampf(hull_aabb.size.z * 0.48, 0.5, 2.8)
		)


func get_bow_world_bounds() -> Dictionary:
	var col_shape: CollisionShape3D = get_active_collision_shape()
	if col_shape == null or col_shape.shape == null:
		var fallback_pos: Vector3 = global_position if is_inside_tree() else transform.origin
		return {
			"valid": false,
			"center": fallback_pos,
			"half_x": 0.475,
			"half_y": 0.375,
			"half_z": 0.45,
		}

	var col_xform: Transform3D = (
		col_shape.global_transform
		if is_inside_tree() and col_shape.is_inside_tree()
		else transform * col_shape.transform
	)
	var sx: float = maxf(col_xform.basis.x.length(), 0.001)
	var sy: float = maxf(col_xform.basis.y.length(), 0.001)
	var sz: float = maxf(col_xform.basis.z.length(), 0.001)

	var shape: Shape3D = col_shape.shape
	var half_x: float = 0.475
	var half_y: float = 0.375
	var half_z: float = 0.45

	if shape is BoxShape3D:
		var box: BoxShape3D = shape as BoxShape3D
		half_x = box.size.x * 0.5 * sx
		half_y = box.size.y * 0.5 * sy
		half_z = box.size.z * 0.5 * sz
	elif shape is SphereShape3D:
		var sphere: SphereShape3D = shape as SphereShape3D
		half_x = sphere.radius * sx
		half_y = sphere.radius * sy
		half_z = sphere.radius * sz
	elif shape is CylinderShape3D:
		var cyl: CylinderShape3D = shape as CylinderShape3D
		half_x = cyl.radius * sx
		half_y = cyl.height * 0.5 * sy
		half_z = cyl.radius * sz
	elif shape is CapsuleShape3D:
		var cap: CapsuleShape3D = shape as CapsuleShape3D
		half_x = cap.radius * sx
		half_y = cap.height * 0.5 * sy
		half_z = cap.radius * sz

	return {
		"valid": true,
		"center": col_xform.origin,
		"half_x": maxf(half_x, 0.05),
		"half_y": maxf(half_y, 0.05),
		"half_z": maxf(half_z, 0.05),
	}


func get_water_contact_factor(ocean: Ocean) -> float:
	if ocean == null or not visible or (is_inside_tree() and not is_visible_in_tree()):
		return 0.0
	var bounds: Dictionary = get_bow_world_bounds()
	if not bool(bounds["valid"]):
		return 0.0

	var center: Vector3 = bounds["center"] as Vector3
	var half_y: float = float(bounds["half_y"])
	var water_y: float = ocean.get_wave_height(center)
	var bottom: float = center.y - half_y
	var top: float = center.y + half_y
	var margin: float = 0.55

	if water_y < bottom - margin or water_y > top + margin:
		return 0.0

	var low_factor: float = smoothstep(bottom - margin, bottom, water_y)
	var high_factor: float = 1.0 - smoothstep(top, top + margin, water_y)
	return clampf(minf(low_factor, high_factor), 0.0, 1.0)


func update_bow_wake(ocean: Ocean, split_intensity: float) -> void:
	if ocean == null:
		return

	var active: bool = (
		split_intensity > 0.015
		and visible
		and (not is_inside_tree() or is_visible_in_tree())
	)

	if active:
		var bounds: Dictionary = get_bow_world_bounds()
		var bow_center: Vector3 = bounds["center"] as Vector3
		var bow_half_width: float = maxf(float(bounds["half_z"]), 0.25)
		ocean.update_bow_wake_trail(
			true,
			bow_center,
			bow_half_width,
			split_intensity,
			wake_segment_spacing,
			wake_lifetime
		)
	else:
		ocean.update_bow_wake_trail(
			false,
			Vector3.ZERO,
			0.45,
			0.0,
			wake_segment_spacing,
			wake_lifetime
		)
