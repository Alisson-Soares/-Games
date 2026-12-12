class_name Boat
extends Node3D
## Embarcação de resgate modular: flutuação nas ondas, propulsão, piloto automático e máscara de água.

@export var ocean: Ocean = null
@export var waterline_offset: float = 0.18
@export var heave_smoothing: float = 6.0
@export var tilt_smoothing: float = 4.5
@export var tilt_response: float = 0.85
@export var max_tilt_degrees: float = 22.0

@export_group("Propulsion")
@export var max_forward_speed: float = 8.0
@export var max_reverse_speed: float = 3.5
@export var acceleration: float = 4.0
@export var turn_speed_radians: float = 0.9

@export_group("Water Cutout Mask")
@export var gray_hull_bounds_min: Vector3 = Vector3(-2.777, -0.554, -0.780)
@export var gray_hull_bounds_max: Vector3 = Vector3(2.748, 0.550, 0.825)
@export var gray_hull_bow_taper_x: float = -2.088
@export var gray_hull_bow_tip_half_width: float = 0.185
@export var hull_mask_inset: float = 0.10

@export_group("Navigation Safety")
@export var min_navigable_depth: float = 1.8
@export var operational_boundary_margin: float = 8.0

@onready var visual_root: Node3D = $VisualRoot as Node3D
@onready var collision_body: BoatCollisionRig = $CollisionBody as BoatCollisionRig
@onready var cabin_collision: StaticBody3D = $CabinCollision as StaticBody3D
@onready var buoyancy_points: Node3D = $BuoyancyPoints as Node3D
@onready var bow_point: Marker3D = $BuoyancyPoints/BowPoint as Marker3D
@onready var stern_point: Marker3D = $BuoyancyPoints/SternPoint as Marker3D
@onready var port_point: Marker3D = $BuoyancyPoints/PortPoint as Marker3D
@onready var starboard_point: Marker3D = $BuoyancyPoints/StarboardPoint as Marker3D
@onready var control_panel_marker: Node3D = $MountPoints/ControlPanel as Node3D
@onready var ladder_marker: Node3D = $MountPoints/Ladder as Node3D
@onready var tether_reel: TetherReel = $MountPoints/TetherReel as TetherReel

var autopilot_enabled: bool = false
var autopilot_target_speed: float = 0.0
var current_forward_speed: float = 0.0

var _pilot_throttle: float = 0.0
var _pilot_steer: float = 0.0
var _last_frame_delta_position: Vector3 = Vector3.ZERO
var _last_frame_delta_yaw: float = 0.0
var _previous_global_transform: Transform3D = Transform3D.IDENTITY
var _previous_yaw: float = 0.0


func _ready() -> void:
	add_to_group(&"boat")
	process_physics_priority = -10
	if ocean == null:
		ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean
	snap_to_ocean_surface()
	_previous_global_transform = global_transform
	_previous_yaw = rotation.y


func _physics_process(delta: float) -> void:
	_previous_global_transform = global_transform
	_previous_yaw = rotation.y

	_update_propulsion(delta)
	_update_buoyancy(delta)
	_sync_ocean_water_mask()

	_last_frame_delta_position = global_position - _previous_global_transform.origin
	_last_frame_delta_yaw = wrapf(rotation.y - _previous_yaw, -PI, PI)


func snap_to_ocean_surface() -> void:
	if ocean == null:
		ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean
	if ocean == null:
		return
	if bow_point == null or stern_point == null or port_point == null or starboard_point == null:
		return

	var target: Dictionary = _sample_buoyancy_target()
	global_position.y = target["y"] as float
	rotation.x = target["rot_x"] as float
	rotation.z = target["rot_z"] as float
	_previous_global_transform = global_transform
	_previous_yaw = rotation.y
	_sync_ocean_water_mask()


func _update_propulsion(delta: float) -> void:
	var target_speed: float = 0.0
	if autopilot_enabled:
		target_speed = autopilot_target_speed
		if not is_zero_approx(_pilot_throttle):
			target_speed = _pilot_throttle * (max_forward_speed if _pilot_throttle > 0.0 else max_reverse_speed)
	else:
		if _pilot_throttle >= 0.0:
			target_speed = _pilot_throttle * max_forward_speed
		else:
			target_speed = _pilot_throttle * max_reverse_speed

	current_forward_speed = move_toward(current_forward_speed, target_speed, acceleration * delta)

	if not is_zero_approx(_pilot_steer):
		var steer_factor: float = clampf(absf(current_forward_speed) / 2.0, 0.35, 1.0)
		rotation.y += _pilot_steer * turn_speed_radians * steer_factor * delta

	if not is_zero_approx(current_forward_speed):
		var forward_dir: Vector3 = -global_transform.basis.x
		forward_dir.y = 0.0
		if forward_dir.length_squared() > 0.0001:
			forward_dir = forward_dir.normalized()
			var delta_move: Vector3 = forward_dir * current_forward_speed * delta
			delta_move = _constrain_boat_navigation(delta_move)
			global_position += delta_move


func _constrain_boat_navigation(delta_move: Vector3) -> Vector3:
	if ocean == null or not ocean.has_method(&"get_seabed_height"):
		return delta_move

	var constrained: Vector3 = delta_move
	var proposed: Vector3 = global_position + constrained

	# 1. Contenção suave no núcleo operacional delimitado.
	var max_r: float = maxf(ocean.get_operational_radius() - operational_boundary_margin, 40.0)
	var cur_xz := Vector2(global_position.x, global_position.z)
	var radial_xz := Vector2(proposed.x, proposed.z)
	var r_len: float = radial_xz.length()
	if r_len > max_r and r_len > 0.001:
		var out_dir := radial_xz / r_len
		var move_2d := Vector2(constrained.x, constrained.z)
		if cur_xz.length() <= max_r:
			move_2d -= out_dir * (r_len - max_r)
		else:
			var out_comp: float = move_2d.dot(out_dir)
			if out_comp > 0.0:
				move_2d -= out_dir * out_comp
		constrained.x = move_2d.x
		constrained.z = move_2d.y
		current_forward_speed *= 0.85

	# 2. Proteção contra encalhe em ilhas e baixios muito rasos (deslizamento pela encosta).
	var move_xz := Vector2(constrained.x, constrained.z)
	if move_xz.length_squared() <= 0.000001:
		return constrained

	var probe_dir: Vector2 = move_xz.normalized()
	var center_pos := Vector3(global_position.x + constrained.x, 0.0, global_position.z + constrained.z)
	var lead_pos := Vector3(center_pos.x + probe_dir.x * 2.4, 0.0, center_pos.z + probe_dir.y * 2.4)
	var h_center: float = ocean.get_seabed_height(center_pos)
	var h_lead: float = ocean.get_seabed_height(lead_pos)

	var hit_pos: Vector3 = lead_pos if h_lead >= h_center else center_pos
	var hit_h: float = maxf(h_center, h_lead)
	if hit_h > -min_navigable_depth:
		var step: float = 1.5
		var hx0: float = ocean.get_seabed_height(hit_pos + Vector3(-step, 0.0, 0.0))
		var hx1: float = ocean.get_seabed_height(hit_pos + Vector3(step, 0.0, 0.0))
		var hz0: float = ocean.get_seabed_height(hit_pos + Vector3(0.0, 0.0, -step))
		var hz1: float = ocean.get_seabed_height(hit_pos + Vector3(0.0, 0.0, step))
		var uphill := Vector2(hx1 - hx0, hz1 - hz0)
		if uphill.length_squared() > 0.0001:
			uphill = uphill.normalized()
			var into_slope: float = move_xz.dot(uphill)
			if into_slope > 0.0:
				move_xz -= uphill * into_slope
				constrained.x = move_xz.x
				constrained.z = move_xz.y
				current_forward_speed *= 0.72

	return constrained


func _update_buoyancy(delta: float) -> void:
	if ocean == null:
		ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean
	if ocean == null:
		return
	if bow_point == null or stern_point == null or port_point == null or starboard_point == null:
		return

	var target: Dictionary = _sample_buoyancy_target()
	var target_y: float = target["y"] as float
	var target_rot_x: float = target["rot_x"] as float
	var target_rot_z: float = target["rot_z"] as float

	var heave_alpha: float = 1.0 - exp(-heave_smoothing * delta)
	var tilt_alpha: float = 1.0 - exp(-tilt_smoothing * delta)

	global_position.y = lerpf(global_position.y, target_y, heave_alpha)
	rotation.x = lerp_angle(rotation.x, target_rot_x, tilt_alpha)
	rotation.z = lerp_angle(rotation.z, target_rot_z, tilt_alpha)


func _sample_buoyancy_target() -> Dictionary:
	var yaw_basis := Basis(Vector3.UP, rotation.y)
	var base_xz := Vector3(global_position.x, 0.0, global_position.z)

	var h_bow: float = ocean.get_wave_height(base_xz + yaw_basis * bow_point.position)
	var h_stern: float = ocean.get_wave_height(base_xz + yaw_basis * stern_point.position)
	var h_port: float = ocean.get_wave_height(base_xz + yaw_basis * port_point.position)
	var h_starboard: float = ocean.get_wave_height(base_xz + yaw_basis * starboard_point.position)
	var h_center: float = ocean.get_wave_height(base_xz)

	var avg_4: float = (h_bow + h_stern + h_port + h_starboard) * 0.25
	var effective_wave_y: float = maxf(avg_4, avg_4 * 0.4 + h_center * 0.6)
	var target_y: float = effective_wave_y + waterline_offset

	var dist_x: float = maxf(absf(stern_point.position.x - bow_point.position.x), 0.1)
	var dist_z: float = maxf(absf(starboard_point.position.z - port_point.position.z), 0.1)
	var max_tilt_rad: float = deg_to_rad(max_tilt_degrees)

	var target_rot_z: float = clampf(atan((h_stern - h_bow) / dist_x) * tilt_response, -max_tilt_rad, max_tilt_rad)
	var target_rot_x: float = clampf(atan((h_port - h_starboard) / dist_z) * tilt_response, -max_tilt_rad, max_tilt_rad)

	return {
		"y": target_y,
		"rot_x": target_rot_x,
		"rot_z": target_rot_z,
	}


func get_effective_hull_water_mask() -> Dictionary:
	var inset: float = maxf(hull_mask_inset, 0.0)
	var min_pt := Vector3(
		gray_hull_bounds_min.x + inset,
		gray_hull_bounds_min.y,
		gray_hull_bounds_min.z + inset
	)
	var max_pt := Vector3(
		gray_hull_bounds_max.x - inset,
		gray_hull_bounds_max.y,
		gray_hull_bounds_max.z - inset
	)
	var tip_half_w: float = maxf(gray_hull_bow_tip_half_width - inset, 0.05)
	return {
		"min": min_pt,
		"max": max_pt,
		"bow_taper_x": gray_hull_bow_taper_x,
		"bow_tip_half_width": tip_half_w,
	}


func _sync_ocean_water_mask() -> void:
	if ocean == null:
		return
	var hull_mask: Dictionary = get_effective_hull_water_mask()
	var cabin_box: Dictionary = get_cabin_box_local()
	ocean.update_boat_water_mask(
		true,
		global_transform,
		hull_mask["min"] as Vector3,
		hull_mask["max"] as Vector3,
		float(hull_mask["bow_taper_x"]),
		float(hull_mask["bow_tip_half_width"]),
		cabin_box["center"] as Vector3,
		cabin_box["half_extents"] as Vector3
	)


func get_cabin_box_local() -> Dictionary:
	if cabin_collision != null:
		for child: Node in cabin_collision.get_children():
			if child is CollisionShape3D:
				var col: CollisionShape3D = child as CollisionShape3D
				if col.shape is BoxShape3D:
					var box: BoxShape3D = col.shape as BoxShape3D
					return {
						"center": cabin_collision.transform.origin + col.transform.origin,
						"half_extents": box.size * 0.5,
					}
	return {
		"center": Vector3(-1.545, 0.78, 0.025),
		"half_extents": Vector3(1.375, 0.65, 0.81),
	}


func transform_point_from_previous_frame(world_point: Vector3) -> Vector3:
	var local_prev: Vector3 = _previous_global_transform.affine_inverse() * world_point
	return global_transform * local_prev


func set_pilot_input(throttle: float, steer: float) -> void:
	_pilot_throttle = clampf(throttle, -1.0, 1.0)
	_pilot_steer = clampf(steer, -1.0, 1.0)


func clear_pilot_input() -> void:
	_pilot_throttle = 0.0
	_pilot_steer = 0.0


func toggle_autopilot() -> bool:
	if autopilot_enabled:
		autopilot_enabled = false
		autopilot_target_speed = 0.0
	else:
		autopilot_enabled = true
		autopilot_target_speed = maxf(current_forward_speed, max_forward_speed * 0.55)
	return autopilot_enabled


func get_last_frame_delta_position() -> Vector3:
	return _last_frame_delta_position


func get_last_frame_delta_yaw() -> float:
	return _last_frame_delta_yaw


func get_pilot_stand_global_position() -> Vector3:
	return to_global(Vector3(-1.05, 0.28, 0.0))


func get_tether_anchor_global_position() -> Vector3:
	if tether_reel != null:
		return tether_reel.get_anchor_global_position()
	return to_global(Vector3(2.329, 0.609, -0.426))


func get_tether_reel() -> TetherReel:
	return tether_reel


func get_deck_spawn_global_position() -> Vector3:
	return to_global(Vector3(1.1, 0.24, 0.0))


func get_deck_return_global_position() -> Vector3:
	if ladder_marker != null:
		return to_global(Vector3(1.4, 0.26, 0.30))
	return to_global(Vector3(1.1, 0.26, 0.0))


func set_ocean(target_ocean: Ocean) -> void:
	ocean = target_ocean
	_sync_ocean_water_mask()


func rebuild_collisions() -> int:
	if collision_body == null:
		return 0
	var count: int = collision_body.rebuild_collision()
	if cabin_collision != null:
		collision_body.fit_cabin_water_blocker(cabin_collision)
	return count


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

	_sync_ocean_water_mask()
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
