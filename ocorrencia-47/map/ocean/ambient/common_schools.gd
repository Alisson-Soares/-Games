class_name CommonSchools
extends Node3D
## Cardumes comuns low poly via MultiMeshInstance3D para leitura espacial e fuga misteriosa.

@export_range(12, 120, 4) var fish_count: int = 44
@export var active_distance_radius: float = 70.0
@export var school_orbit_radius: float = 7.5
@export var swim_speed: float = 1.8
@export var flee_speed: float = 7.5
@export var flee_duration: float = 4.5
@export var suppress_fade_speed: float = 1.6
@export var seed_offset: int = 4721

var _ocean: Ocean = null
var _focus_node: Node3D = null
var _multimesh_instance: MultiMeshInstance3D = null
var _multimesh: MultiMesh = null

var _anchors: Array[Vector3] = []
var _fish_anchor_idx: PackedInt32Array = PackedInt32Array()
var _fish_phase: PackedFloat32Array = PackedFloat32Array()
var _fish_radius_factor: PackedFloat32Array = PackedFloat32Array()
var _fish_height_offset: PackedFloat32Array = PackedFloat32Array()
var _fish_size: PackedFloat32Array = PackedFloat32Array()
var _fish_world_pos: PackedVector3Array = PackedVector3Array()
var _fish_flee_dir: PackedVector3Array = PackedVector3Array()

var _time: float = 0.0
var _suppressed: bool = false
var _visibility_blend: float = 1.0
var _flee_timer: float = 0.0
var _is_active_rendered: bool = false


func _ready() -> void:
	_setup_default_anchors()
	_setup_multimesh()
	_update_transforms(0.0)


func bind_ocean(target_ocean: Ocean, target_focus: Node3D = null) -> void:
	_ocean = target_ocean
	if target_focus != null:
		_focus_node = target_focus


func reposition_near_wrecks(wreck_positions: Array[Vector3]) -> void:
	_anchors.clear()
	for pos: Vector3 in wreck_positions:
		if _anchors.size() >= 5:
			break
		var anchor_y: float = pos.y + 1.8
		if _ocean != null and is_instance_valid(_ocean):
			var sb_y: float = _ocean.get_seabed_height(pos)
			var w_y: float = _ocean.get_wave_height(pos)
			if w_y - sb_y < 3.0:
				continue
			anchor_y = clampf(lerpf(sb_y, w_y, 0.45), sb_y + 1.4, w_y - 1.6)
		_anchors.append(Vector3(pos.x, anchor_y, pos.z))

	if _anchors.size() < 4:
		_setup_default_anchors(true)

	_assign_fish_to_anchors()
	_update_transforms(0.0)


func set_suppressed(suppressed: bool) -> void:
	_suppressed = suppressed


func flee_from_point(origin: Vector3) -> void:
	_flee_timer = maxf(flee_duration, 0.5)
	for i: int in range(fish_count):
		var fish_p: Vector3 = _fish_world_pos[i]
		var away: Vector3 = fish_p - origin
		away.y *= 0.25
		if away.length_squared() <= 0.0001:
			var ang: float = _fish_phase[i]
			away = Vector3(cos(ang), 0.0, sin(ang))
		_fish_flee_dir[i] = away.normalized()


func reset_school() -> void:
	_suppressed = false
	_visibility_blend = 1.0
	_flee_timer = 0.0
	_assign_fish_to_anchors()
	_update_transforms(0.0)


func is_suppressed() -> bool:
	return _suppressed


func is_fleeing() -> bool:
	return _flee_timer > 0.0


func is_active() -> bool:
	return _is_active_rendered


func get_fish_count() -> int:
	return fish_count


func _process(delta: float) -> void:
	if _multimesh_instance == null or _multimesh == null:
		return

	var target_blend: float = 0.0 if _suppressed else 1.0
	_visibility_blend = move_toward(_visibility_blend, target_blend, maxf(suppress_fade_speed, 0.1) * delta)
	if _visibility_blend <= 0.005:
		_is_active_rendered = false
		_multimesh_instance.visible = false
		return

	var focus_pos: Vector3 = _get_focus_position()
	if not _is_any_anchor_near(focus_pos):
		_is_active_rendered = false
		_multimesh_instance.visible = false
		return

	_time += delta
	if _flee_timer > 0.0:
		_flee_timer = maxf(_flee_timer - delta, 0.0)

	_is_active_rendered = true
	_multimesh_instance.visible = true
	_update_transforms(delta)


func _setup_default_anchors(append_only: bool = false) -> void:
	if not append_only:
		_anchors.clear()
	var defaults: Array[Vector3] = [
		Vector3(14.0, -3.2, -10.0),
		Vector3(-22.0, -4.0, 12.0),
		Vector3(28.0, -5.5, 22.0),
		Vector3(-30.0, -5.0, -28.0),
		Vector3(6.0, -4.2, 30.0),
	]
	for d: Vector3 in defaults:
		if _anchors.size() >= 5:
			break
		_anchors.append(d)


func _setup_multimesh() -> void:
	if _multimesh_instance != null and is_instance_valid(_multimesh_instance):
		return

	var fish_mesh: ArrayMesh = _build_lowpoly_fish_mesh()
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.mesh = fish_mesh
	_multimesh.instance_count = fish_count

	_fish_anchor_idx.resize(fish_count)
	_fish_phase.resize(fish_count)
	_fish_radius_factor.resize(fish_count)
	_fish_height_offset.resize(fish_count)
	_fish_size.resize(fish_count)
	_fish_world_pos.resize(fish_count)
	_fish_flee_dir.resize(fish_count)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_offset
	for i: int in range(fish_count):
		_fish_anchor_idx[i] = i % maxi(_anchors.size(), 1)
		_fish_phase[i] = rng.randf_range(0.0, TAU)
		_fish_radius_factor[i] = rng.randf_range(0.32, 1.0)
		_fish_height_offset[i] = rng.randf_range(-1.4, 1.4)
		_fish_size[i] = rng.randf_range(0.85, 1.30)
		_fish_flee_dir[i] = Vector3.RIGHT

	_assign_fish_to_anchors()

	var fish_mat := StandardMaterial3D.new()
	fish_mat.albedo_color = Color(0.28, 0.34, 0.38, 1.0)
	fish_mat.roughness = 0.72
	fish_mat.metallic = 0.14
	fish_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_multimesh_instance = MultiMeshInstance3D.new()
	_multimesh_instance.name = "CommonSchoolsMultiMesh"
	_multimesh_instance.top_level = true
	_multimesh_instance.transform = Transform3D.IDENTITY
	_multimesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_multimesh_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_multimesh_instance.custom_aabb = AABB(Vector3(-400.0, -140.0, -400.0), Vector3(800.0, 180.0, 800.0))
	_multimesh_instance.multimesh = _multimesh
	_multimesh_instance.material_override = fish_mat
	add_child(_multimesh_instance)
	_multimesh_instance.global_transform = Transform3D.IDENTITY


func _build_lowpoly_fish_mesh() -> ArrayMesh:
	# Silhueta facetada simples de 6 vértices (nariz em -Z, cauda em +Z).
	var nose := Vector3(0.0, 0.0, -0.22)
	var top := Vector3(0.0, 0.075, -0.02)
	var bottom := Vector3(0.0, -0.075, -0.02)
	var left := Vector3(-0.055, 0.0, -0.02)
	var right := Vector3(0.055, 0.0, -0.02)
	var tail := Vector3(0.0, 0.0, 0.24)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tris: Array[Vector3] = [
		nose, top, right,
		nose, right, bottom,
		nose, bottom, left,
		nose, left, top,
		tail, right, top,
		tail, bottom, right,
		tail, left, bottom,
		tail, top, left,
	]
	for v: Vector3 in tris:
		st.add_vertex(v)
	st.generate_normals()
	return st.commit()


func _assign_fish_to_anchors() -> void:
	if _anchors.is_empty():
		_setup_default_anchors()
	var anchor_count: int = maxi(_anchors.size(), 1)
	for i: int in range(fish_count):
		var a_idx: int = i % anchor_count
		_fish_anchor_idx[i] = a_idx
		var anchor: Vector3 = _anchors[a_idx]
		var ang: float = _fish_phase[i]
		var rad: float = school_orbit_radius * _fish_radius_factor[i]
		_fish_world_pos[i] = anchor + Vector3(cos(ang) * rad, _fish_height_offset[i], sin(ang) * rad)


func _update_transforms(delta: float) -> void:
	if _multimesh == null or _anchors.is_empty():
		return
	var fish_scale_mult: float = clampf(_visibility_blend, 0.0, 1.0)
	var is_currently_fleeing: bool = _flee_timer > 0.0
	var anchor_count: int = _anchors.size()

	for i: int in range(fish_count):
		var anchor: Vector3 = _anchors[_fish_anchor_idx[i] % anchor_count]
		var pos: Vector3 = _fish_world_pos[i]
		var dir: Vector3 = Vector3.FORWARD

		if is_currently_fleeing:
			dir = _fish_flee_dir[i]
			pos += dir * (flee_speed * delta)
		else:
			var speed_factor: float = 0.65 + (1.0 - _fish_radius_factor[i]) * 0.55
			var ang: float = _fish_phase[i] + _time * (swim_speed / maxf(school_orbit_radius, 1.0)) * speed_factor
			var rad: float = school_orbit_radius * _fish_radius_factor[i]
			var bob: float = sin(_time * 1.4 + _fish_phase[i] * 2.0) * 0.35
			var desired := Vector3(
				anchor.x + cos(ang) * rad,
				anchor.y + _fish_height_offset[i] + bob,
				anchor.z + sin(ang) * rad
			)
			var to_desired: Vector3 = desired - pos
			var horiz_to := Vector3(to_desired.x, 0.0, to_desired.z)
			if horiz_to.length_squared() > 0.0001:
				dir = to_desired.normalized()
			else:
				dir = Vector3(-sin(ang), 0.0, cos(ang))
			pos = pos.lerp(desired, clampf(delta * 2.8, 0.0, 1.0))

		if _ocean != null and is_instance_valid(_ocean):
			var sb_y: float = _ocean.get_seabed_height(pos)
			var w_y: float = _ocean.get_wave_height(pos)
			var min_y: float = sb_y + 0.9
			var max_y: float = w_y - 1.2
			if max_y > min_y:
				pos.y = clampf(pos.y, min_y, max_y)
			else:
				pos.y = (min_y + max_y) * 0.5

		_fish_world_pos[i] = pos
		var look_dir: Vector3 = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
		var up_vec: Vector3 = Vector3.UP if absf(look_dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
		var fish_basis := Basis.looking_at(look_dir, up_vec)
		var s_val: float = _fish_size[i] * fish_scale_mult
		fish_basis = fish_basis.scaled(Vector3(s_val, s_val, s_val))
		_multimesh.set_instance_transform(i, Transform3D(fish_basis, pos))


func _get_focus_position() -> Vector3:
	if _focus_node != null and is_instance_valid(_focus_node) and _focus_node.is_inside_tree():
		return _focus_node.global_position
	if is_inside_tree():
		var vp: Viewport = get_viewport()
		var cam: Camera3D = vp.get_camera_3d() if vp != null else null
		if cam != null:
			return cam.global_position
	return Vector3.ZERO


func _is_any_anchor_near(focus_pos: Vector3) -> bool:
	var r_sq: float = active_distance_radius * active_distance_radius
	if _flee_timer > 0.0:
		return true
	for anchor: Vector3 in _anchors:
		var dx: float = anchor.x - focus_pos.x
		var dz: float = anchor.z - focus_pos.z
		if dx * dx + dz * dz <= r_sq:
			return true
	return false
