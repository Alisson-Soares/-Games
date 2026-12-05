extends MeshInstance3D
class_name TetherCable

@export var boat: RigidBody3D
@export var boat_anchor: Marker3D
@export var diver_anchor: Marker3D

@export_group("Elastic Physics")
@export var rest_length: float = 16.0
@export var max_stretch: float = 8.0
@export var elastic_pull_strength: float = 12.0
@export var stretch_drag: float = 4.0
@export var outward_swim_resistance: float = 0.92
@export var max_boundary_pull: float = 14.0
@export var boat_pull_force: float = 1600.0
@export var boat_vertical_pull_scale: float = 0.25
@export var boat_torque_arm_scale: float = 0.35

@export_group("Visual Cable")
@export var segments: int = 20
@export var cable_radius: float = 0.028
@export var max_slack_sag: float = 2.6
@export_range(0.0, 0.99, 0.01) var warning_stretch_threshold: float = 0.60
@export var slack_color: Color = Color(0.92, 0.86, 0.34, 1.0)
@export var warning_color: Color = Color(0.98, 0.48, 0.10, 1.0)
@export var max_tension_color: Color = Color(1.0, 0.14, 0.10, 1.0)
@export var color_smooth_speed: float = 10.0

var is_active: bool = false
var is_cut: bool = false
var strain_tell_level: int = 0
var current_length: float = 0.0
var stretch_distance: float = 0.0
var tension_ratio: float = 0.0

var _immediate_mesh: ImmediateMesh
var _material: StandardMaterial3D
var _dir_to_boat: Vector3 = Vector3.ZERO
var _time: float = 0.0
var _default_rest_length: float = 16.0
var _default_max_stretch: float = 8.0
var _current_color: Color = Color(0.92, 0.86, 0.34, 1.0)


func _ready() -> void:
	# Run after Ocean (-10) and before Boat/Diver (0) so tension_ratio is ready each physics tick
	process_physics_priority = -5

	_default_rest_length = rest_length
	_default_max_stretch = max_stretch

	if boat == null:
		boat = get_node_or_null("../Boat") as RigidBody3D
	if boat_anchor == null:
		boat_anchor = get_node_or_null("../Boat/TetherAnchor") as Marker3D
	if diver_anchor == null:
		diver_anchor = get_node_or_null("../Diver/TetherAttachPoint") as Marker3D

	_immediate_mesh = ImmediateMesh.new()
	mesh = _immediate_mesh
	extra_cull_margin = 2.0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_material = StandardMaterial3D.new()
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.roughness = 0.6
	_material.emission_enabled = true
	_current_color = slack_color
	_material.albedo_color = slack_color
	_material.emission = slack_color * 0.25
	material_override = _material

	var settings: Node = get_node_or_null("/root/GameSettings")
	if settings != null:
		if settings.has_method("get_max_rope_length"):
			apply_max_rope_length(float(settings.get_max_rope_length()))
		if settings.has_signal("debug_settings_changed") and not settings.debug_settings_changed.is_connected(_on_debug_settings_changed):
			settings.debug_settings_changed.connect(_on_debug_settings_changed)

	set_active(false)


func apply_max_rope_length(max_total_length: float) -> void:
	var clamped_total: float = maxf(max_total_length, 4.0)
	var default_total: float = maxf(_default_rest_length + _default_max_stretch, 0.01)
	var rest_ratio: float = clampf(_default_rest_length / default_total, 0.25, 0.9)
	rest_length = clamped_total * rest_ratio
	max_stretch = maxf(0.5, clamped_total - rest_length)


func _on_debug_settings_changed() -> void:
	var settings: Node = get_node_or_null("/root/GameSettings")
	if settings != null and settings.has_method("get_max_rope_length"):
		apply_max_rope_length(float(settings.get_max_rope_length()))


func set_active(active: bool) -> void:
	if active and is_cut:
		return
	is_active = active
	visible = active
	set_physics_process(active)
	set_process(active)
	if not active:
		strain_tell_level = 0
		current_length = 0.0
		stretch_distance = 0.0
		tension_ratio = 0.0
		_dir_to_boat = Vector3.ZERO
		_current_color = slack_color
		if _material != null:
			_material.albedo_color = slack_color
			_material.emission = slack_color * 0.25
		if _immediate_mesh != null:
			_immediate_mesh.clear_surfaces()


func set_strain_tell(level: int) -> void:
	strain_tell_level = maxi(level, 0)


func cut_cable() -> void:
	is_cut = true
	strain_tell_level = 0
	set_active(false)


func filter_diver_desired_velocity(desired_vel: Vector3) -> Vector3:
	if not is_active or tension_ratio <= 0.0 or _dir_to_boat == Vector3.ZERO:
		return desired_vel

	var outward_dir: Vector3 = -_dir_to_boat
	var v_out: float = desired_vel.dot(outward_dir)
	if v_out > 0.0:
		var outward_scale: float = maxf(0.0, 1.0 - tension_ratio * outward_swim_resistance)
		desired_vel -= outward_dir * (v_out * (1.0 - outward_scale))
	return desired_vel


func apply_diver_tether(diver_velocity: Vector3, delta: float) -> Vector3:
	if not is_active or stretch_distance <= 0.0 or _dir_to_boat == Vector3.ZERO:
		return diver_velocity

	var t_curve: float = 0.65 * tension_ratio + 0.35 * tension_ratio * tension_ratio
	diver_velocity += _dir_to_boat * (elastic_pull_strength * t_curve * delta)

	var boat_vel: Vector3 = boat.linear_velocity if boat != null else Vector3.ZERO
	var rel_v_to_boat: float = (diver_velocity - boat_vel).dot(_dir_to_boat)
	if rel_v_to_boat < 0.0:
		diver_velocity -= _dir_to_boat * (rel_v_to_boat * minf(stretch_drag * delta, 0.6))
	elif rel_v_to_boat > 0.0:
		diver_velocity -= _dir_to_boat * (rel_v_to_boat * minf(stretch_drag * 0.45 * delta, 0.4))

	var max_length: float = rest_length + max_stretch
	if current_length >= max_length:
		var v_out: float = (diver_velocity - boat_vel).dot(-_dir_to_boat)
		if v_out > 0.0:
			diver_velocity += _dir_to_boat * v_out
		var excess: float = current_length - max_length
		diver_velocity += _dir_to_boat * minf(excess * max_boundary_pull, 6.0) * delta

	return diver_velocity


func _physics_process(_delta: float) -> void:
	if not is_active or boat_anchor == null or diver_anchor == null:
		return

	var delta_vec: Vector3 = boat_anchor.global_position - diver_anchor.global_position
	current_length = delta_vec.length()
	_dir_to_boat = delta_vec / current_length if current_length > 0.001 else Vector3.ZERO
	stretch_distance = maxf(0.0, current_length - rest_length)
	tension_ratio = clampf(stretch_distance / maxf(max_stretch, 0.01), 0.0, 1.0)

	if stretch_distance > 0.0 and boat != null:
		var t_curve: float = 0.65 * tension_ratio + 0.35 * tension_ratio * tension_ratio
		var force_dir: Vector3 = -_dir_to_boat
		force_dir.y *= boat_vertical_pull_scale
		var boat_force: Vector3 = force_dir * (boat_pull_force * t_curve)
		var offset: Vector3 = (boat_anchor.global_position - boat.global_position) * boat_torque_arm_scale
		boat.apply_force(boat_force, offset)


func _process(delta: float) -> void:
	if not is_active or boat_anchor == null or diver_anchor == null:
		return
	_time += delta
	var target_color: Color = _compute_target_color(tension_ratio)
	_current_color = _current_color.lerp(target_color, 1.0 - exp(-color_smooth_speed * delta))
	_rebuild_cable_mesh()


func _compute_target_color(ratio: float) -> Color:
	if ratio < warning_stretch_threshold:
		return slack_color
	var t: float = clampf((ratio - warning_stretch_threshold) / maxf(1.0 - warning_stretch_threshold, 0.001), 0.0, 1.0)
	return warning_color.lerp(max_tension_color, t)


func _rebuild_cable_mesh() -> void:
	_immediate_mesh.clear_surfaces()

	var p_start: Vector3 = boat_anchor.global_position
	var p_end: Vector3 = diver_anchor.global_position
	var span: Vector3 = p_end - p_start
	var dist: float = span.length()
	if dist < 0.001:
		return

	var warn_t: float = clampf((tension_ratio - warning_stretch_threshold) / maxf(1.0 - warning_stretch_threshold, 0.001), 0.0, 1.0)
	var final_col: Color = _current_color
	var emit_strength: float = lerpf(0.25, 0.85, warn_t)
	if strain_tell_level == 1:
		var pulse_a: float = 0.5 + 0.5 * sin(_time * 16.0)
		final_col = final_col.lerp(Color(1.0, 0.72, 0.25, 1.0), 0.45 + 0.35 * pulse_a)
		emit_strength = maxf(emit_strength, 0.9 + 0.5 * pulse_a)
	elif strain_tell_level >= 2:
		var pulse_b: float = 0.5 + 0.5 * sin(_time * 32.0)
		final_col = Color(1.0, 0.12, 0.08, 1.0).lerp(Color(1.0, 0.92, 0.75, 1.0), pulse_b * 0.65)
		emit_strength = 1.6 + 0.8 * pulse_b

	_material.albedo_color = final_col
	_material.emission = final_col * emit_strength

	var seg_count: int = maxi(segments, 4)
	var slack: float = maxf(0.0, rest_length - dist)
	var sag: float = minf(slack * 0.45, max_slack_sag)
	var vib_amp: float = maxf(0.0, (tension_ratio - 0.65) / 0.35) * 0.016
	if strain_tell_level == 1:
		vib_amp = maxf(vib_amp, 0.024)
	elif strain_tell_level >= 2:
		vib_amp = maxf(vib_amp, 0.045)

	var dir_norm: Vector3 = span / dist
	var ref_up: Vector3 = Vector3.RIGHT if absf(dir_norm.dot(Vector3.UP)) > 0.92 else Vector3.UP
	var vib_side: Vector3 = dir_norm.cross(ref_up).normalized()

	var points: Array[Vector3] = []
	points.resize(seg_count + 1)
	for i in range(seg_count + 1):
		var u: float = float(i) / float(seg_count)
		var pt: Vector3 = p_start.lerp(p_end, u)
		var arch: float = 4.0 * u * (1.0 - u)
		pt.y -= sag * arch
		if vib_amp > 0.0:
			pt += vib_side * (sin(_time * 42.0 + u * PI * 3.0) * vib_amp * arch)
		points[i] = pt

	var r: float = cable_radius * lerpf(1.0, 0.72, tension_ratio)
	var ring_verts: Array[PackedVector3Array] = []
	ring_verts.resize(seg_count + 1)

	var prev_side: Vector3 = vib_side
	for i in range(seg_count + 1):
		var tangent: Vector3
		if i == 0:
			tangent = (points[1] - points[0]).normalized()
		elif i == seg_count:
			tangent = (points[seg_count] - points[seg_count - 1]).normalized()
		else:
			tangent = (points[i + 1] - points[i - 1]).normalized()

		if tangent.length_squared() < 0.0001:
			tangent = dir_norm

		var side: Vector3 = prev_side - tangent * prev_side.dot(tangent)
		if side.length_squared() < 0.0001:
			var alt_up: Vector3 = Vector3.RIGHT if absf(tangent.dot(Vector3.UP)) > 0.92 else Vector3.UP
			side = tangent.cross(alt_up)
		side = side.normalized()
		var up: Vector3 = side.cross(tangent).normalized()
		prev_side = side

		var center: Vector3 = points[i]
		var ring := PackedVector3Array([
			center + side * r,
			center + up * r,
			center - side * r,
			center - up * r,
		])
		ring_verts[i] = ring

	_immediate_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
	for i in range(seg_count):
		var r0: PackedVector3Array = ring_verts[i]
		var r1: PackedVector3Array = ring_verts[i + 1]
		for k in range(4):
			var k_next: int = (k + 1) % 4
			var a: Vector3 = r0[k]
			var b: Vector3 = r0[k_next]
			var c: Vector3 = r1[k_next]
			var d: Vector3 = r1[k]
			var n0: Vector3 = (b - a).cross(c - a).normalized()
			_immediate_mesh.surface_set_normal(n0)
			_immediate_mesh.surface_add_vertex(a)
			_immediate_mesh.surface_add_vertex(b)
			_immediate_mesh.surface_add_vertex(c)

			var n1: Vector3 = (c - a).cross(d - a).normalized()
			_immediate_mesh.surface_set_normal(n1)
			_immediate_mesh.surface_add_vertex(a)
			_immediate_mesh.surface_add_vertex(c)
			_immediate_mesh.surface_add_vertex(d)
	_immediate_mesh.surface_end()
