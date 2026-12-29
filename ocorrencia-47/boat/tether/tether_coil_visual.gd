class_name TetherCoilVisual
extends Node3D
## Rolo helicoidal procedural low-poly (ArrayMesh gerado uma única vez + shader discard).

const COIL_SHADER: Shader = preload("res://boat/tether/tether_coil.gdshader")
const MAX_COIL_LAYERS: int = 64

@export var core_radius: float = 0.106
@export var max_outer_radius: float = 0.405
@export var spool_width: float = 0.68
@export var rope_radius: float = 0.020
@export var rope_pitch_multiplier: float = 1.12
@export var layer_step_multiplier: float = 0.90
@export_range(5, 8, 1) var tube_sides: int = 5
@export_range(8, 24, 1) var steps_per_turn: int = 12
@export var coil_winding_sign: float = -1.0
@export var drum_rotation_axis: Vector3 = Vector3.RIGHT

var turns_per_layer: int = 1
var active_layers: int = 0
var total_stored_length: float = 0.0
var total_turns: float = 0.0
var remaining_length: float = 0.0
var remaining_turns: float = 0.0
var spool_rotation_radians: float = 0.0
var exit_local: Vector3 = Vector3(0.0, 0.0, -0.126)

var _coil_pivot: Node3D = null
var _spool_coil: MeshInstance3D = null
var _exit_point_node: Marker3D = null
var _coil_material: ShaderMaterial = null
var _coil_mesh: ArrayMesh = null

var _layer_radii: PackedFloat32Array = PackedFloat32Array()
var _layer_turn_lengths: PackedFloat32Array = PackedFloat32Array()
var _layer_turns: PackedFloat32Array = PackedFloat32Array()
var _layer_cum_lengths: PackedFloat32Array = PackedFloat32Array()
var _layer_cum_turns: PackedFloat32Array = PackedFloat32Array()
var _rope_pitch: float = 0.0448
var _layer_step: float = 0.036

var _cached_signature: String = ""
var _warned_overflow_max_length: float = -1.0


func bind_nodes(pivot: Node3D, mesh_instance: MeshInstance3D, exit_node: Marker3D) -> void:
	_coil_pivot = pivot
	_spool_coil = mesh_instance
	_exit_point_node = exit_node

	if _coil_pivot != null:
		_coil_pivot.scale = Vector3.ONE

	if _coil_material == null:
		_coil_material = ShaderMaterial.new()
		_coil_material.shader = COIL_SHADER
		_coil_material.set_shader_parameter(&"remaining_ratio", 1.0)
		_coil_material.set_shader_parameter(&"rope_color", Color(0.74, 0.72, 0.65, 1.0))
		_coil_material.set_shader_parameter(&"alert_color", Color(0.95, 0.12, 0.10, 1.0))
		_coil_material.set_shader_parameter(&"alert_mix", 0.0)
		_coil_material.set_shader_parameter(&"roughness_value", 0.88)
		_coil_material.set_shader_parameter(&"emission_strength", 0.0)

	if _spool_coil != null:
		_spool_coil.scale = Vector3.ONE
		_spool_coil.material_override = _coil_material
		if _coil_mesh != null:
			_spool_coil.mesh = _coil_mesh


func configure_geometry(
	p_core_radius: float,
	p_max_outer_radius: float,
	p_spool_width: float,
	p_rope_radius: float,
	p_pitch_mult: float,
	p_layer_mult: float,
	p_tube_sides: int,
	p_winding_sign: float,
	p_rotation_axis: Vector3
) -> void:
	core_radius = maxf(p_core_radius, 0.01)
	max_outer_radius = maxf(p_max_outer_radius, core_radius + 0.02)
	spool_width = maxf(p_spool_width, 0.05)
	rope_radius = maxf(p_rope_radius, 0.004)
	rope_pitch_multiplier = maxf(p_pitch_mult, 1.0)
	layer_step_multiplier = maxf(p_layer_mult, 0.5)
	tube_sides = clampi(p_tube_sides, 5, 8)
	coil_winding_sign = 1.0 if p_winding_sign >= 0.0 else -1.0
	drum_rotation_axis = p_rotation_axis.normalized() if p_rotation_axis.length_squared() > 0.0001 else Vector3.RIGHT


func rebuild_if_needed(target_max_length: float, force: bool = false) -> bool:
	var safe_max: float = maxf(target_max_length, 0.5)
	var sig: String = "%.4f|%.4f|%.4f|%.4f|%.4f|%.3f|%.3f|%d|%d|%.1f" % [
		safe_max,
		core_radius,
		max_outer_radius,
		spool_width,
		rope_radius,
		rope_pitch_multiplier,
		layer_step_multiplier,
		tube_sides,
		steps_per_turn,
		coil_winding_sign,
	]
	if not force and sig == _cached_signature and _coil_mesh != null:
		return false

	_cached_signature = sig
	_build_capacity(safe_max)
	_build_static_coil_array_mesh()
	return true


func length_to_coil(rem_len: float) -> Dictionary:
	return _length_to_coil(rem_len)


func _length_to_coil(rem_len: float) -> Dictionary:
	if _layer_radii.is_empty() or total_stored_length <= 0.0001:
		var empty_r: float = core_radius + rope_radius
		return {
			"layer": 0,
			"active_layers": 0,
			"radius": empty_r,
			"layer_ratio": 0.0,
			"total_turns": 0.0,
			"unwound_turns": 0.0,
			"exit_axial": 0.0,
			"remaining_ratio": 0.0,
			"drum_angle_rad": 0.0,
			"exit_local": Vector3(0.0, 0.0, -empty_r),
		}

	var clamped_rem: float = clampf(rem_len, 0.0, total_stored_length)
	var rem_ratio: float = clampf(clamped_rem / maxf(total_stored_length, 0.001), 0.0, 1.0)
	var sign_w: float = 1.0 if coil_winding_sign >= 0.0 else -1.0
	var half_span_x: float = float(maxi(turns_per_layer - 1, 0)) * _rope_pitch * 0.5

	if clamped_rem <= 0.0005:
		var base_r: float = _layer_radii[0]
		var full_angle: float = sign_w * total_turns * TAU
		return {
			"layer": 0,
			"active_layers": 0,
			"radius": base_r,
			"layer_ratio": 0.0,
			"total_turns": 0.0,
			"unwound_turns": total_turns,
			"exit_axial": 0.0,
			"remaining_ratio": 0.0,
			"drum_angle_rad": full_angle,
			"exit_local": Vector3(0.0, 0.0, -base_r),
		}

	var len_left: float = clamped_rem
	var rem_turns: float = 0.0
	var act_layers: int = 0
	var top_layer_idx: int = 0
	var top_radius: float = _layer_radii[0]
	var top_layer_ratio: float = 0.0
	var exit_x: float = 0.0

	for layer_idx: int in range(_layer_radii.size()):
		if len_left <= 0.0005:
			break
		var r: float = _layer_radii[layer_idx]
		var turn_len: float = maxf(_layer_turn_lengths[layer_idx], 0.001)
		var layer_cap_turns: float = _layer_turns[layer_idx]
		var layer_max_len: float = turn_len * layer_cap_turns
		var layer_used_len: float = minf(len_left, layer_max_len)
		var layer_turns_used: float = layer_used_len / turn_len

		rem_turns += layer_turns_used
		act_layers = layer_idx + 1
		top_layer_idx = layer_idx
		top_radius = r
		top_layer_ratio = clampf(layer_turns_used / maxf(float(turns_per_layer), 1.0), 0.0, 1.0)
		len_left -= layer_used_len

		var dir_sign: float = 1.0 if (layer_idx % 2) == 0 else -1.0
		var start_x: float = -half_span_x if dir_sign > 0.0 else half_span_x
		exit_x = clampf(start_x + dir_sign * layer_turns_used * _rope_pitch, -half_span_x, half_span_x)

	var unwound_turns: float = maxf(total_turns - rem_turns, 0.0)
	var drum_angle_rad: float = sign_w * unwound_turns * TAU

	return {
		"layer": top_layer_idx,
		"active_layers": act_layers,
		"radius": top_radius,
		"layer_ratio": top_layer_ratio,
		"total_turns": rem_turns,
		"unwound_turns": unwound_turns,
		"exit_axial": exit_x,
		"remaining_ratio": rem_ratio,
		"drum_angle_rad": drum_angle_rad,
		"exit_local": Vector3(exit_x, 0.0, -top_radius),
	}


func update_coil_state(
	paid_out_length: float,
	max_length_val: float,
	drum_mesh: MeshInstance3D,
	drum_rest_transform: Transform3D,
	rope_color: Color,
	alert_mix: float,
	alert_color: Color,
	emission_strength: float
) -> Dictionary:
	if _layer_radii.is_empty():
		rebuild_if_needed(max_length_val, true)

	var safe_max: float = maxf(max_length_val, 0.001)
	var ratio: float = clampf(paid_out_length / safe_max, 0.0, 1.0)
	if ratio >= 0.999:
		ratio = 1.0
	var rem_len: float = total_stored_length * (1.0 - ratio)
	var state: Dictionary = _length_to_coil(rem_len)

	remaining_length = rem_len
	remaining_turns = float(state["total_turns"])
	active_layers = int(state["active_layers"])
	spool_rotation_radians = float(state["drum_angle_rad"])
	exit_local = state["exit_local"] as Vector3

	var rot_axis: Vector3 = drum_rotation_axis.normalized() if drum_rotation_axis.length_squared() > 0.0001 else Vector3.RIGHT
	var drum_rot_basis := Basis(rot_axis, spool_rotation_radians)

	if _coil_pivot != null:
		_coil_pivot.transform = Transform3D(drum_rot_basis, Vector3.ZERO)
	if drum_mesh != null and is_instance_valid(drum_mesh):
		drum_mesh.transform = drum_rest_transform * Transform3D(drum_rot_basis, Vector3.ZERO)

	if _exit_point_node != null:
		_exit_point_node.position = exit_local

	var rem_ratio: float = float(state["remaining_ratio"])
	if _coil_material != null:
		_coil_material.set_shader_parameter(&"remaining_ratio", rem_ratio)
		_coil_material.set_shader_parameter(&"rope_color", rope_color)
		_coil_material.set_shader_parameter(&"alert_color", alert_color)
		_coil_material.set_shader_parameter(&"alert_mix", clampf(alert_mix, 0.0, 1.0))
		_coil_material.set_shader_parameter(&"emission_strength", clampf(emission_strength, 0.0, 0.5))

	if _spool_coil != null:
		_spool_coil.visible = rem_ratio > 0.001

	return state


static func strip_embedded_rope_surface(drum_mesh: MeshInstance3D) -> void:
	if drum_mesh == null or not is_instance_valid(drum_mesh):
		return
	if drum_mesh.has_meta(&"_rope_surface_stripped"):
		return
	var src_mesh: Mesh = drum_mesh.mesh
	if src_mesh == null:
		return

	var surf_count: int = src_mesh.get_surface_count()
	if surf_count <= 1:
		drum_mesh.set_meta(&"_rope_surface_stripped", true)
		return

	var keep_indices: Array[int] = []
	var found_rope_surface: bool = false
	for s: int in range(surf_count):
		var mat: Material = drum_mesh.get_surface_override_material(s)
		if mat == null:
			mat = src_mesh.surface_get_material(s)
		var mat_name: String = mat.resource_name.to_lower() if mat != null else ""
		if mat_name.contains("rope") or mat_name.contains("corda"):
			found_rope_surface = true
		else:
			keep_indices.append(s)

	if not found_rope_surface or keep_indices.is_empty():
		drum_mesh.set_meta(&"_rope_surface_stripped", true)
		return

	var clean_mesh := ArrayMesh.new()
	for new_idx: int in range(keep_indices.size()):
		var old_idx: int = keep_indices[new_idx]
		var prim_type: Mesh.PrimitiveType = Mesh.PRIMITIVE_TRIANGLES
		var arrays: Array = src_mesh.surface_get_arrays(old_idx)
		if src_mesh is ArrayMesh:
			prim_type = (src_mesh as ArrayMesh).surface_get_primitive_type(old_idx)
		clean_mesh.add_surface_from_arrays(prim_type, arrays)
		var keep_mat: Material = drum_mesh.get_surface_override_material(old_idx)
		if keep_mat == null:
			keep_mat = src_mesh.surface_get_material(old_idx)
		if keep_mat != null:
			clean_mesh.surface_set_material(new_idx, keep_mat)

	drum_mesh.mesh = clean_mesh
	drum_mesh.set_meta(&"_rope_surface_stripped", true)


func _build_capacity(target_total: float) -> void:
	_layer_radii.clear()
	_layer_turn_lengths.clear()
	_layer_turns.clear()
	_layer_cum_lengths.clear()
	_layer_cum_turns.clear()
	total_stored_length = 0.0
	total_turns = 0.0

	_rope_pitch = maxf(2.0 * rope_radius * rope_pitch_multiplier, 0.008)
	_layer_step = maxf(2.0 * rope_radius * layer_step_multiplier, 0.006)

	var usable_width: float = maxf(spool_width - 2.0 * rope_radius, _rope_pitch)
	turns_per_layer = maxi(1, int(floor(usable_width / _rope_pitch)))
	var max_center_radius: float = maxf(max_outer_radius - rope_radius, core_radius + rope_radius)

	var layer_idx: int = 0
	var exceeded_flange: bool = false
	while total_stored_length < target_total - 0.001 and layer_idx < MAX_COIL_LAYERS:
		var r: float = core_radius + rope_radius + float(layer_idx) * _layer_step
		if r > max_center_radius + 0.0001:
			exceeded_flange = true
			break
		var turn_len: float = sqrt(pow(TAU * r, 2.0) + pow(_rope_pitch, 2.0))
		var remaining_needed: float = target_total - total_stored_length
		var max_layer_len: float = turn_len * float(turns_per_layer)
		var used_len: float = minf(remaining_needed, max_layer_len)
		var used_turns: float = used_len / maxf(turn_len, 0.001)

		_layer_radii.append(r)
		_layer_turn_lengths.append(turn_len)
		_layer_turns.append(used_turns)
		total_stored_length += used_len
		total_turns += used_turns
		_layer_cum_lengths.append(total_stored_length)
		_layer_cum_turns.append(total_turns)
		layer_idx += 1

	if exceeded_flange and not is_equal_approx(_warned_overflow_max_length, target_total):
		_warned_overflow_max_length = target_total
		push_warning(
			"TetherCoilVisual: max_length %.1f m excede limite interno das abas (max_outer_radius=%.3f m); capacidade visual clamped em %.1f m."
			% [target_total, max_outer_radius, total_stored_length]
		)

	remaining_length = total_stored_length
	remaining_turns = total_turns
	active_layers = _layer_radii.size()


func _build_static_coil_array_mesh() -> void:
	var points := PackedVector3Array()
	var u_values := PackedFloat32Array()

	if total_stored_length <= 0.001 or _layer_radii.is_empty():
		_coil_mesh = ArrayMesh.new()
		if _spool_coil != null:
			_spool_coil.mesh = _coil_mesh
			_spool_coil.visible = false
		return

	var sign_w: float = 1.0 if coil_winding_sign >= 0.0 else -1.0
	var half_span_x: float = float(maxi(turns_per_layer - 1, 0)) * _rope_pitch * 0.5
	var cum_len_start: float = 0.0
	var cum_turns_start: float = 0.0
	var safe_total_len: float = maxf(total_stored_length, 0.001)

	for layer_idx: int in range(_layer_radii.size()):
		var r: float = _layer_radii[layer_idx]
		var turn_len: float = _layer_turn_lengths[layer_idx]
		var turns_used: float = _layer_turns[layer_idx]
		var dir_sign: float = 1.0 if (layer_idx % 2) == 0 else -1.0
		var start_x: float = -half_span_x if dir_sign > 0.0 else half_span_x
		var steps: int = maxi(int(ceil(turns_used * float(steps_per_turn))), 1)
		var first_s: int = 0 if layer_idx == 0 else 1

		for s: int in range(first_s, steps + 1):
			var frac_turns: float = minf(float(s) / float(steps_per_turn), turns_used)
			var cum_turns: float = cum_turns_start + frac_turns
			var cum_len: float = cum_len_start + frac_turns * turn_len
			var theta_mesh: float = (cum_turns - total_turns) * TAU
			var angle: float = sign_w * theta_mesh
			var x_pos: float = clampf(start_x + dir_sign * frac_turns * _rope_pitch, -half_span_x, half_span_x)
			points.append(Vector3(x_pos, sin(angle) * r, -cos(angle) * r))
			u_values.append(clampf(cum_len / safe_total_len, 0.0, 1.0))

		cum_len_start += turns_used * turn_len
		cum_turns_start += turns_used

	var count: int = points.size()
	if count < 2:
		_coil_mesh = ArrayMesh.new()
		if _spool_coil != null:
			_spool_coil.mesh = _coil_mesh
			_spool_coil.visible = false
		return

	var sides: int = clampi(tube_sides, 5, 8)
	var tube_r: float = rope_radius * 0.96
	var ring_verts := PackedVector3Array()
	ring_verts.resize(count * sides)
	var prev_side_a: Vector3 = Vector3.ZERO

	for i: int in range(count):
		var dir: Vector3
		if i == 0:
			dir = points[1] - points[0]
		elif i == count - 1:
			dir = points[count - 1] - points[count - 2]
		else:
			dir = points[i + 1] - points[i - 1]

		if dir.length_squared() <= 0.000001:
			dir = Vector3.UP
		else:
			dir = dir.normalized()

		var side_a: Vector3
		if i == 0 or prev_side_a.length_squared() <= 0.000001:
			var ref_axis: Vector3 = Vector3.RIGHT if absf(dir.dot(Vector3.RIGHT)) < 0.94 else Vector3.UP
			side_a = dir.cross(ref_axis).normalized()
		else:
			side_a = prev_side_a - dir * prev_side_a.dot(dir)
			if side_a.length_squared() <= 0.000001:
				var fallback_axis: Vector3 = Vector3.RIGHT if absf(dir.dot(Vector3.RIGHT)) < 0.94 else Vector3.UP
				side_a = dir.cross(fallback_axis)
			side_a = side_a.normalized()

		var side_b: Vector3 = dir.cross(side_a).normalized()
		prev_side_a = side_a

		var base_idx: int = i * sides
		for k: int in range(sides):
			var ang: float = (float(k) + 0.5) * (TAU / float(sides))
			ring_verts[base_idx + k] = points[i] + (side_a * cos(ang) + side_b * sin(ang)) * tube_r

	var quad_count: int = (count - 1) * sides
	var vert_count: int = quad_count * 6
	var out_verts := PackedVector3Array()
	var out_norms := PackedVector3Array()
	var out_uvs := PackedVector2Array()
	out_verts.resize(vert_count)
	out_norms.resize(vert_count)
	out_uvs.resize(vert_count)

	var w: int = 0
	for i: int in range(count - 1):
		var ra: int = i * sides
		var rb: int = (i + 1) * sides
		var u0: float = u_values[i]
		var u1: float = u_values[i + 1]
		var center_mid: Vector3 = (points[i] + points[i + 1]) * 0.5

		for k: int in range(sides):
			var kn: int = (k + 1) % sides
			var v00: Vector3 = ring_verts[ra + k]
			var v01: Vector3 = ring_verts[ra + kn]
			var v10: Vector3 = ring_verts[rb + k]
			var v11: Vector3 = ring_verts[rb + kn]
			var v_coord0: float = float(k) / float(sides)
			var v_coord1: float = float(k + 1) / float(sides)

			var quad_mid: Vector3 = (v00 + v01 + v10 + v11) * 0.25
			var n0: Vector3 = (v10 - v00).cross(v11 - v00)
			if n0.dot(quad_mid - center_mid) >= 0.0:
				var fn0: Vector3 = n0.normalized() if n0.length_squared() > 0.0000001 else Vector3.UP
				out_verts[w] = v00; out_norms[w] = fn0; out_uvs[w] = Vector2(u0, v_coord0); w += 1
				out_verts[w] = v10; out_norms[w] = fn0; out_uvs[w] = Vector2(u1, v_coord0); w += 1
				out_verts[w] = v11; out_norms[w] = fn0; out_uvs[w] = Vector2(u1, v_coord1); w += 1

				var n1: Vector3 = (v11 - v00).cross(v01 - v00)
				var fn1: Vector3 = n1.normalized() if n1.length_squared() > 0.0000001 else fn0
				out_verts[w] = v00; out_norms[w] = fn1; out_uvs[w] = Vector2(u0, v_coord0); w += 1
				out_verts[w] = v11; out_norms[w] = fn1; out_uvs[w] = Vector2(u1, v_coord1); w += 1
				out_verts[w] = v01; out_norms[w] = fn1; out_uvs[w] = Vector2(u0, v_coord1); w += 1
			else:
				var fn0_f: Vector3 = (-n0).normalized() if n0.length_squared() > 0.0000001 else Vector3.UP
				out_verts[w] = v00; out_norms[w] = fn0_f; out_uvs[w] = Vector2(u0, v_coord0); w += 1
				out_verts[w] = v11; out_norms[w] = fn0_f; out_uvs[w] = Vector2(u1, v_coord1); w += 1
				out_verts[w] = v10; out_norms[w] = fn0_f; out_uvs[w] = Vector2(u1, v_coord0); w += 1

				var n1_f: Vector3 = (v01 - v00).cross(v11 - v00)
				var fn1_f: Vector3 = n1_f.normalized() if n1_f.length_squared() > 0.0000001 else fn0_f
				out_verts[w] = v00; out_norms[w] = fn1_f; out_uvs[w] = Vector2(u0, v_coord0); w += 1
				out_verts[w] = v01; out_norms[w] = fn1_f; out_uvs[w] = Vector2(u0, v_coord1); w += 1
				out_verts[w] = v11; out_norms[w] = fn1_f; out_uvs[w] = Vector2(u1, v_coord1); w += 1

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out_verts
	arrays[Mesh.ARRAY_NORMAL] = out_norms
	arrays[Mesh.ARRAY_TEX_UV] = out_uvs

	_coil_mesh = ArrayMesh.new()
	_coil_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if _spool_coil != null:
		_spool_coil.mesh = _coil_mesh
		_spool_coil.material_override = _coil_material
		_spool_coil.visible = true
