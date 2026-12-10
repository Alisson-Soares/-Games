extends StaticBody3D
class_name CoreBoundary

enum BoundaryShape {
	BOX,
	RADIUS,
}

signal boundary_proximity_changed(proximity_ratio: float, at_limit: bool)

@export var seabed: Node3D
@export var boat: RigidBody3D
@export var diver: CharacterBody3D

@export_group("Core Boundary Limits")
@export var shape_mode: BoundaryShape = BoundaryShape.BOX:
	set(value):
		shape_mode = value
		if is_inside_tree():
			rebuild_boundary()
@export var auto_fit_to_seabed: bool = true:
	set(value):
		auto_fit_to_seabed = value
		if is_inside_tree():
			rebuild_boundary()
@export var seabed_edge_margin: float = 14.0
@export var manual_half_extents: Vector2 = Vector2(138.0, 138.0)
@export var manual_radius: float = 138.0
@export var warning_distance: float = 18.0
@export var soft_pushback_distance: float = 6.0
@export var wall_height: float = 200.0
@export var wall_thickness: float = 6.0
@export var show_proximity_barrier_visual: bool = true

var _effective_half_extents: Vector2 = Vector2(138.0, 138.0)
var _effective_radius: float = 138.0
var _wall_shapes: Array[CollisionShape3D] = []
var _barrier_visual: MeshInstance3D
var _barrier_mat: StandardMaterial3D
var _last_proximity_ratio: float = 0.0
var _last_at_limit: bool = false


func _ready() -> void:
	if seabed == null:
		seabed = get_node_or_null("../Seabed") as Node3D
	if boat == null:
		boat = get_node_or_null("../Boat") as RigidBody3D
	if diver == null:
		diver = get_node_or_null("../Diver") as CharacterBody3D

	if seabed != null and seabed.has_signal("terrain_generated"):
		if not seabed.terrain_generated.is_connected(_on_terrain_generated):
			seabed.terrain_generated.connect(_on_terrain_generated)

	_setup_barrier_visual()
	rebuild_boundary()


func _on_terrain_generated(_seed_used: int, _ratios: Dictionary, _land_points: Array[Dictionary]) -> void:
	rebuild_boundary()


func rebuild_boundary() -> void:
	_compute_effective_bounds()

	for shape_node in _wall_shapes:
		if is_instance_valid(shape_node):
			shape_node.queue_free()
	_wall_shapes.clear()

	if shape_mode == BoundaryShape.BOX:
		_build_box_walls()
	else:
		_build_radius_walls()

	_rebuild_barrier_visual_mesh()


func _compute_effective_bounds() -> void:
	var half_x: float = maxf(manual_half_extents.x, 30.0)
	var half_z: float = maxf(manual_half_extents.y, 30.0)
	var rad: float = maxf(manual_radius, 30.0)

	if auto_fit_to_seabed and seabed != null:
		var t_size_var: Variant = seabed.get("terrain_size")
		if t_size_var != null:
			var t_half: float = float(t_size_var) * 0.5
			var fitted: float = maxf(t_half - seabed_edge_margin, 32.0)
			half_x = fitted
			half_z = fitted
			rad = fitted

	_effective_half_extents = Vector2(half_x, half_z)
	_effective_radius = rad


func _build_box_walls() -> void:
	var hx: float = _effective_half_extents.x
	var hz: float = _effective_half_extents.y
	var thick: float = maxf(wall_thickness, 2.0)
	var span_x: float = hx * 2.0 + thick * 2.0
	var span_z: float = hz * 2.0 + thick * 2.0
	var wall_y: float = -60.0

	var wall_specs: Array[Dictionary] = [
		{"pos": Vector3(0.0, wall_y, -(hz + thick * 0.5)), "size": Vector3(span_x, wall_height, thick)},
		{"pos": Vector3(0.0, wall_y, hz + thick * 0.5), "size": Vector3(span_x, wall_height, thick)},
		{"pos": Vector3(-(hx + thick * 0.5), wall_y, 0.0), "size": Vector3(thick, wall_height, span_z)},
		{"pos": Vector3(hx + thick * 0.5, wall_y, 0.0), "size": Vector3(thick, wall_height, span_z)},
	]

	for i in range(wall_specs.size()):
		var spec: Dictionary = wall_specs[i]
		var box := BoxShape3D.new()
		box.size = spec["size"] as Vector3
		var col := CollisionShape3D.new()
		col.name = "BoundaryWall_%d" % i
		col.shape = box
		col.position = spec["pos"] as Vector3
		add_child(col)
		_wall_shapes.append(col)


func _build_radius_walls() -> void:
	var segments: int = 24
	var rad: float = _effective_radius
	var thick: float = maxf(wall_thickness, 2.0)
	var chord: float = 2.0 * rad * tan(PI / float(segments)) + thick * 0.5
	var wall_y: float = -60.0

	for i in range(segments):
		var angle: float = (float(i) / float(segments)) * TAU
		var dir_x: float = cos(angle)
		var dir_z: float = sin(angle)
		var box := BoxShape3D.new()
		box.size = Vector3(thick, wall_height, chord)
		var col := CollisionShape3D.new()
		col.name = "RadiusWall_%d" % i
		col.shape = box
		col.position = Vector3(dir_x * (rad + thick * 0.5), wall_y, dir_z * (rad + thick * 0.5))
		col.rotation = Vector3(0.0, -angle, 0.0)
		add_child(col)
		_wall_shapes.append(col)


func _setup_barrier_visual() -> void:
	_barrier_visual = get_node_or_null("BarrierVisual") as MeshInstance3D
	if _barrier_visual == null:
		_barrier_visual = MeshInstance3D.new()
		_barrier_visual.name = "BarrierVisual"
		add_child(_barrier_visual)

	_barrier_mat = StandardMaterial3D.new()
	_barrier_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_barrier_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_barrier_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_barrier_mat.albedo_color = Color(0.28, 0.78, 0.96, 0.0)

	_barrier_visual.material_override = _barrier_mat
	_barrier_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_barrier_visual.extra_cull_margin = 30.0
	_barrier_visual.visible = false


func _rebuild_barrier_visual_mesh() -> void:
	if _barrier_visual == null:
		return

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bottom_y: float = -75.0
	var top_y: float = 16.0

	var pts: Array[Vector2] = []
	if shape_mode == BoundaryShape.BOX:
		var hx: float = _effective_half_extents.x
		var hz: float = _effective_half_extents.y
		pts = [
			Vector2(-hx, -hz),
			Vector2(hx, -hz),
			Vector2(hx, hz),
			Vector2(-hx, hz),
			Vector2(-hx, -hz),
		]
	else:
		var segs: int = 48
		for i in range(segs + 1):
			var ang: float = (float(i) / float(segs)) * TAU
			pts.append(Vector2(cos(ang) * _effective_radius, sin(ang) * _effective_radius))

	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var p0 := Vector3(a.x, bottom_y, a.y)
		var p1 := Vector3(b.x, bottom_y, b.y)
		var p2 := Vector3(b.x, top_y, b.y)
		var p3 := Vector3(a.x, top_y, a.y)
		st.add_vertex(p0)
		st.add_vertex(p1)
		st.add_vertex(p2)
		st.add_vertex(p0)
		st.add_vertex(p2)
		st.add_vertex(p3)

	_barrier_visual.mesh = st.commit()


func _physics_process(delta: float) -> void:
	_enforce_boat(delta)
	_enforce_diver()
	_update_proximity_feedback()


func _enforce_boat(delta: float) -> void:
	if boat == null:
		return
	var pos_xz := Vector2(boat.global_position.x, boat.global_position.z)
	var eval: Dictionary = _evaluate_point(pos_xz, 0.0)
	var signed_dist: float = float(eval["signed_dist"])
	var inward: Vector2 = eval["inward_normal"] as Vector2
	var clamped_xz: Vector2 = eval["clamped_xz"] as Vector2

	if signed_dist < soft_pushback_distance:
		var pen_t: float = clampf(1.0 - (signed_dist / maxf(soft_pushback_distance, 0.1)), 0.0, 1.5)
		var inward_3d := Vector3(inward.x, 0.0, inward.y)
		boat.apply_central_force(inward_3d * (11500.0 * pen_t))
		var vel_xz := Vector2(boat.linear_velocity.x, boat.linear_velocity.z)
		var outward_speed: float = -vel_xz.dot(inward)
		if outward_speed > 0.0:
			var damp_vec: Vector2 = inward * (outward_speed * clampf(delta * 12.0, 0.0, 1.0))
			boat.linear_velocity.x += damp_vec.x
			boat.linear_velocity.z += damp_vec.y

	if signed_dist <= 0.0:
		boat.global_position.x = clamped_xz.x
		boat.global_position.z = clamped_xz.y
		var vel_xz2 := Vector2(boat.linear_velocity.x, boat.linear_velocity.z)
		var outward2: float = -vel_xz2.dot(inward)
		if outward2 > 0.0:
			boat.linear_velocity.x += inward.x * outward2
			boat.linear_velocity.z += inward.y * outward2
		if boat.has_method("reset_speed_ramp"):
			boat.reset_speed_ramp()


func _enforce_diver() -> void:
	if diver == null or diver.get("is_active") != true:
		return
	var pos_xz := Vector2(diver.global_position.x, diver.global_position.z)
	var eval: Dictionary = _evaluate_point(pos_xz, 0.0)
	var signed_dist: float = float(eval["signed_dist"])
	var inward: Vector2 = eval["inward_normal"] as Vector2
	var clamped_xz: Vector2 = eval["clamped_xz"] as Vector2

	if signed_dist <= 0.25:
		diver.global_position.x = clamped_xz.x
		diver.global_position.z = clamped_xz.y
		var vel_xz := Vector2(diver.velocity.x, diver.velocity.z)
		var outward_speed: float = -vel_xz.dot(inward)
		if outward_speed > 0.0:
			diver.velocity.x += inward.x * outward_speed
			diver.velocity.z += inward.y * outward_speed


func _update_proximity_feedback() -> void:
	var active_pos: Vector3 = Vector3.ZERO
	if diver != null and diver.get("is_active") == true:
		active_pos = diver.global_position
	elif boat != null:
		active_pos = boat.global_position

	var eval: Dictionary = _evaluate_point(Vector2(active_pos.x, active_pos.z), 0.0)
	var signed_dist: float = float(eval["signed_dist"])
	var at_limit: bool = signed_dist <= 0.65
	var ratio: float = clampf(1.0 - (signed_dist / maxf(warning_distance, 1.0)), 0.0, 1.0)

	if _barrier_visual != null and _barrier_mat != null:
		var show_vis: bool = show_proximity_barrier_visual and signed_dist < (warning_distance + 10.0)
		_barrier_visual.visible = show_vis
		if show_vis:
			var vis_t: float = clampf(1.0 - (signed_dist / maxf(warning_distance + 10.0, 1.0)), 0.0, 1.0)
			var col: Color = Color(0.28, 0.78, 0.96).lerp(Color(1.0, 0.45, 0.22), clampf(ratio, 0.0, 1.0))
			col.a = clampf(vis_t * 0.34, 0.0, 0.34)
			_barrier_mat.albedo_color = col
		else:
			_barrier_mat.albedo_color.a = 0.0

	if not is_equal_approx(ratio, _last_proximity_ratio) or at_limit != _last_at_limit:
		_last_proximity_ratio = ratio
		_last_at_limit = at_limit
		boundary_proximity_changed.emit(ratio, at_limit)


func _evaluate_point(pos_xz: Vector2, extra_margin: float) -> Dictionary:
	if shape_mode == BoundaryShape.RADIUS:
		var rad: float = maxf(_effective_radius - extra_margin, 8.0)
		var dist: float = pos_xz.length()
		var signed_dist: float = rad - dist
		var inward: Vector2 = -pos_xz.normalized() if dist > 0.001 else Vector2(0.0, 1.0)
		var clamped_xz: Vector2 = pos_xz.normalized() * rad if dist > rad and dist > 0.001 else pos_xz
		return {
			"signed_dist": signed_dist,
			"inward_normal": inward,
			"clamped_xz": clamped_xz,
		}

	var hx: float = maxf(_effective_half_extents.x - extra_margin, 8.0)
	var hz: float = maxf(_effective_half_extents.y - extra_margin, 8.0)
	var dx: float = hx - absf(pos_xz.x)
	var dz: float = hz - absf(pos_xz.y)
	var min_d: float = minf(dx, dz)

	var clamped_x: float = clampf(pos_xz.x, -hx, hx)
	var clamped_z: float = clampf(pos_xz.y, -hz, hz)
	var inward_vec := Vector2.ZERO
	if pos_xz.x > hx or (dx <= dz and pos_xz.x >= 0.0):
		inward_vec.x = -1.0
	elif pos_xz.x < -hx or (dx <= dz and pos_xz.x < 0.0):
		inward_vec.x = 1.0
	if pos_xz.y > hz or (dz < dx and pos_xz.y >= 0.0):
		inward_vec.y = -1.0
	elif pos_xz.y < -hz or (dz < dx and pos_xz.y < 0.0):
		inward_vec.y = 1.0
	if inward_vec.length_squared() > 0.001:
		inward_vec = inward_vec.normalized()

	return {
		"signed_dist": min_d,
		"inward_normal": inward_vec,
		"clamped_xz": Vector2(clamped_x, clamped_z),
	}


func is_point_inside(world_pos: Vector3, extra_margin: float = 0.0) -> bool:
	var eval: Dictionary = _evaluate_point(Vector2(world_pos.x, world_pos.z), extra_margin)
	return float(eval["signed_dist"]) > 0.0


func clamp_point_xz(world_pos: Vector3, extra_margin: float = 0.0) -> Vector3:
	var eval: Dictionary = _evaluate_point(Vector2(world_pos.x, world_pos.z), extra_margin)
	var clamped_xz: Vector2 = eval["clamped_xz"] as Vector2
	return Vector3(clamped_xz.x, world_pos.y, clamped_xz.y)


func get_effective_bounds_info() -> String:
	if shape_mode == BoundaryShape.RADIUS:
		return "Raio do núcleo: %.0f m" % _effective_radius
	return "Caixa do núcleo: ±%.0f m x ±%.0f m" % [_effective_half_extents.x, _effective_half_extents.y]
