class_name TetherFreeRopeVisual
extends Node3D
## Trecho livre dinâmico da corda: pontos-guia no casco, catenária, afinamento, vibração e tubo low-poly flat-shaded.

@export_range(12, 24, 1) var segment_count: int = 18
@export_range(5, 8, 1) var tube_sides: int = 5
@export var base_rope_radius: float = 0.020
@export_range(0.5, 1.0, 0.01) var tension_thin_min_scale: float = 0.72
@export_range(0.2, 0.98, 0.02) var vibration_tension_threshold: float = 0.60
@export_range(0.0, 0.04, 0.001) var vibration_amplitude: float = 0.012
@export var vibration_frequency: float = 36.0
@export var cut_stub_length: float = 0.38

var _rope_mesh_instance: MeshInstance3D = null
var _immediate_mesh: ImmediateMesh = null
var _material: StandardMaterial3D = null


func bind_mesh_instance(target_mesh_instance: MeshInstance3D) -> void:
	_rope_mesh_instance = target_mesh_instance
	if _immediate_mesh == null:
		_immediate_mesh = ImmediateMesh.new()
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		_material.roughness = 0.86
		_material.metallic = 0.0
		_material.metallic_specular = 0.14
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_material.albedo_color = Color(0.74, 0.72, 0.65, 1.0)
		_material.emission_enabled = true
		_material.emission = Color.BLACK
		_material.emission_energy_multiplier = 0.0

	if _rope_mesh_instance != null:
		_rope_mesh_instance.mesh = _immediate_mesh
		_rope_mesh_instance.material_override = _material
		_rope_mesh_instance.top_level = true
		_rope_mesh_instance.global_transform = Transform3D.IDENTITY
		_rope_mesh_instance.visible = false


func configure(
	p_segments: int,
	p_sides: int,
	p_base_radius: float,
	p_thin_min_scale: float,
	p_vib_threshold: float,
	p_vib_amp: float,
	p_vib_freq: float
) -> void:
	segment_count = clampi(p_segments, 12, 24)
	tube_sides = clampi(p_sides, 5, 8)
	base_rope_radius = maxf(p_base_radius, 0.004)
	tension_thin_min_scale = clampf(p_thin_min_scale, 0.5, 1.0)
	vibration_tension_threshold = clampf(p_vib_threshold, 0.2, 0.98)
	vibration_amplitude = clampf(p_vib_amp, 0.0, 0.04)
	vibration_frequency = maxf(p_vib_freq, 1.0)


func clear() -> void:
	if _immediate_mesh != null:
		_immediate_mesh.clear_surfaces()
	if _rope_mesh_instance != null:
		_rope_mesh_instance.visible = false


func get_fairlead_local(boat: Boat, reel_local: Vector3) -> Vector3:
	if boat == null or not is_instance_valid(boat):
		return reel_local
	var hull_aabb: AABB = boat.get_hull_aabb_local()
	var cabin_aabb: AABB = boat.get_cabin_aabb_local()
	var lane_x: float = clampf(reel_local.x, cabin_aabb.end.x + 0.55, hull_aabb.end.x - 0.25)
	var gunwale_y: float = hull_aabb.end.y
	var port_outer_z: float = hull_aabb.position.z - 0.06
	return Vector3(lane_x, gunwale_y + 0.04, port_outer_z)


func compute_boat_guide_points_local(
	boat: Boat,
	reel_local: Vector3,
	attach_world: Vector3,
	allow_direct_on_deck: bool = false
) -> Array[Vector3]:
	var guides: Array[Vector3] = []
	if boat == null or not is_instance_valid(boat):
		return guides

	var lp: Vector3 = boat.to_local(attach_world)
	var hull_aabb: AABB = boat.get_hull_aabb_local()
	var cabin_aabb: AABB = boat.get_cabin_aabb_local()
	var deck_y: float = boat.get_deck_floor_y_local()
	var fairlead: Vector3 = get_fairlead_local(boat, reel_local)

	var gunwale_y: float = hull_aabb.end.y
	var port_outer_z: float = hull_aabb.position.z - 0.08
	var starboard_outer_z: float = hull_aabb.end.z + 0.10
	var stern_outer_x: float = hull_aabb.end.x + 0.14
	var bow_outer_x: float = hull_aabb.position.x - 0.16
	var keel_outer_y: float = hull_aabb.position.y - 0.14

	# Exceção única: jogador em pé no convés aberto de popa ou item no estágio final sobre a borda de bombordo.
	if allow_direct_on_deck:
		if (
			lp.x >= cabin_aabb.end.x + 0.05
			and lp.x <= hull_aabb.end.x - 0.12
			and lp.z >= hull_aabb.position.z + 0.08
			and lp.z <= hull_aabb.end.z - 0.08
			and lp.y >= deck_y - 0.05
		):
			return guides

	# Todo o restante (água, borda, estibordo, proa, fundo, Stage 0) sai EXCLUSIVAMENTE pelo passa-cabo fixo de bombordo.
	guides.append(fairlead)

	# 1. Lado de bombordo (-Z): saída direta do passa-cabo para a água/item sem tocar no casco.
	if lp.z <= hull_aabb.position.z - 0.02:
		return guides

	# 2. Bem abaixo da quilha: desce por fora de bombordo até o nível da quilha antes de cruzar sob o casco.
	if lp.y < keel_outer_y:
		guides.append(Vector3(
			clampf(lp.x, hull_aabb.position.x, hull_aabb.end.x),
			keel_outer_y,
			port_outer_z - 0.04
		))
		return guides

	# 3. Metade de popa / estibordo / escada (+Z): contorna externamente pelo canto de popa-bombordo.
	if lp.x >= cabin_aabb.get_center().x:
		var wrap_y: float = clampf(lp.y, keel_outer_y, gunwale_y + 0.02)
		guides.append(Vector3(stern_outer_x, wrap_y, port_outer_z - 0.04))
		if lp.z > hull_aabb.end.z - 0.05 and lp.x < stern_outer_x:
			guides.append(Vector3(stern_outer_x, wrap_y, starboard_outer_z))
		elif lp.x < hull_aabb.end.x and lp.y < gunwale_y:
			guides.append(Vector3(stern_outer_x, wrap_y, clampf(lp.z, port_outer_z, starboard_outer_z)))
		return guides

	# 4. Metade de proa (-X): contorna externamente pela lateral de bombordo e proa.
	var wrap_y_bow: float = clampf(lp.y, keel_outer_y, gunwale_y + 0.02)
	guides.append(Vector3(bow_outer_x, wrap_y_bow, port_outer_z - 0.06))
	if lp.z > hull_aabb.position.z + 0.05:
		if lp.z > hull_aabb.end.z - 0.05 and lp.x > bow_outer_x:
			guides.append(Vector3(bow_outer_x, wrap_y_bow, starboard_outer_z))
		elif lp.x > hull_aabb.position.x:
			guides.append(Vector3(bow_outer_x, wrap_y_bow, clampf(lp.z, port_outer_z, starboard_outer_z)))
	return guides


func compute_polyline_span(exit_world: Vector3, guide_worlds: Array[Vector3], end_world: Vector3) -> float:
	var total: float = 0.0
	var prev: Vector3 = exit_world
	for gp: Vector3 in guide_worlds:
		total += prev.distance_to(gp)
		prev = gp
	total += prev.distance_to(end_world)
	return total


func build_rope_points(
	exit_world: Vector3,
	guide_worlds: Array[Vector3],
	rope_end_world: Vector3,
	paid_out_length: float,
	tension_ratio: float,
	vibration_phase: float,
	tell_state: int,
	boat: Boat
) -> Dictionary:
	var waypoints := PackedVector3Array()
	waypoints.append(exit_world)
	for gp: Vector3 in guide_worlds:
		waypoints.append(gp)
	waypoints.append(rope_end_world)

	var span: float = _measure_polyline_length(waypoints)
	var has_guides: bool = not guide_worlds.is_empty()
	var guide_prefix_len: float = 0.0
	if has_guides:
		for wi: int in range(1, waypoints.size() - 1):
			guide_prefix_len += waypoints[wi - 1].distance_to(waypoints[wi])

	var point_count: int = clampi(segment_count, 12, 24) + 1
	var sampled: PackedVector3Array = _sample_polyline(waypoints, point_count)

	var clamped_tension: float = clampf(tension_ratio, 0.0, 1.0)
	var excess_sq: float = maxf(0.0, paid_out_length * paid_out_length - span * span)
	var excess_sag: float = sqrt(excess_sq) * 0.38
	var natural_drape: float = clampf(span * 0.055, 0.04, 0.45)
	var slack_weight: float = pow(1.0 - clamped_tension, 1.5)
	var sag_max: float = clampf(excess_sag + natural_drape, 0.0, 1.35) * slack_weight

	var chord_dir: Vector3 = rope_end_world - exit_world
	if chord_dir.length_squared() <= 0.0001:
		chord_dir = Vector3.DOWN
	else:
		chord_dir = chord_dir.normalized()
	var ref_up: Vector3 = Vector3.UP if absf(chord_dir.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var perp_a: Vector3 = chord_dir.cross(ref_up).normalized()
	var perp_b: Vector3 = chord_dir.cross(perp_a).normalized()

	var vib_factor: float = 0.0
	if clamped_tension >= vibration_tension_threshold:
		vib_factor = clampf(
			(clamped_tension - vibration_tension_threshold) / maxf(1.0 - vibration_tension_threshold, 0.05),
			0.0,
			1.0
		)
	if tell_state == 1: # TELL_EARLY
		vib_factor = maxf(vib_factor, 0.38)
	elif tell_state == 2: # TELL_IMMINENT
		vib_factor = maxf(vib_factor, 0.95)
	var vib_amp: float = vibration_amplitude * vib_factor

	var has_boat: bool = boat != null and is_instance_valid(boat)
	var hull_aabb: AABB = boat.get_hull_aabb_local() if has_boat else AABB()
	var cabin_aabb: AABB = boat.get_cabin_aabb_local() if has_boat else AABB()
	var deck_y: float = boat.get_deck_floor_y_local() if has_boat else 0.0
	var aft_min_x: float = cabin_aabb.end.x - 0.15
	var aft_max_x: float = hull_aabb.end.x - 0.12
	var hull_center_z: float = hull_aabb.get_center().z
	var deck_half_z: float = maxf(hull_aabb.size.z * 0.5 - 0.07, 0.3)
	var deck_clamp_y: float = deck_y + base_rope_radius + 0.015
	var hull_guard: AABB = hull_aabb.grow(base_rope_radius + 0.03)
	var cabin_guard: AABB = cabin_aabb.grow(base_rope_radius + 0.04)
	var free_span_len: float = maxf(span - guide_prefix_len, 0.001)

	for i: int in range(1, point_count - 1):
		var t: float = float(i) / float(point_count - 1)
		var d_along: float = t * span
		var pt: Vector3 = sampled[i]

		if has_guides and d_along <= guide_prefix_len + 0.001:
			# Trecho preso entre o tambor, o passa-cabo fixo e os cantos externos permanece tenso e sem barriga.
			sampled[i] = pt
			continue

		var free_t: float = clampf((d_along - guide_prefix_len) / free_span_len, 0.0, 1.0) if has_guides else t
		var env: float = pow(sin(free_t * PI), 1.35)
		pt.y -= sag_max * env

		if vib_amp > 0.0001:
			var w1: float = sin(vibration_phase + free_t * 8.0)
			var w2: float = 0.45 * cos(vibration_phase * 1.3 + free_t * 5.0)
			pt += (perp_a * w1 + perp_b * w2) * (vib_amp * env)

		if has_boat:
			var lp: Vector3 = boat.to_local(pt)
			if has_guides:
				if hull_guard.has_point(lp):
					lp = _push_point_outside_aabb(lp, hull_guard, true)
				if cabin_guard.has_point(lp):
					lp = _push_point_outside_aabb(lp, cabin_guard, false)
				pt = boat.to_global(lp)
			elif (
				lp.x >= aft_min_x
				and lp.x <= aft_max_x
				and absf(lp.z - hull_center_z) <= deck_half_z
				and lp.y >= deck_y - 0.25
				and lp.y < deck_clamp_y
			):
				lp.y = deck_clamp_y
				pt = boat.to_global(lp)
		sampled[i] = pt

	sampled[0] = exit_world
	sampled[point_count - 1] = rope_end_world
	return {
		"points": sampled,
		"current_span": span,
	}


func _push_point_outside_aabb(lp: Vector3, box: AABB, allow_below: bool) -> Vector3:
	var d_port: float = absf(lp.z - box.position.z)
	var d_starb: float = absf(box.end.z - lp.z)
	var d_bow: float = absf(lp.x - box.position.x)
	var d_stern: float = absf(box.end.x - lp.x)
	var best: float = d_port
	var out: Vector3 = Vector3(lp.x, lp.y, box.position.z - 0.01)

	if d_starb < best:
		best = d_starb
		out = Vector3(lp.x, lp.y, box.end.z + 0.01)
	if d_bow < best:
		best = d_bow
		out = Vector3(box.position.x - 0.01, lp.y, lp.z)
	if d_stern < best:
		best = d_stern
		out = Vector3(box.end.x + 0.01, lp.y, lp.z)
	if allow_below:
		var d_below: float = absf(lp.y - box.position.y)
		if d_below < best:
			out = Vector3(lp.x, box.position.y - 0.01, lp.z)
	return out


func render_rope(points: PackedVector3Array, tension_factor: float, color: Color, emission_strength: float) -> void:
	if _immediate_mesh == null or _rope_mesh_instance == null:
		return
	_immediate_mesh.clear_surfaces()
	if points.size() < 2:
		_rope_mesh_instance.visible = false
		return

	var span: float = points[0].distance_to(points[points.size() - 1])
	if span <= 0.005:
		_rope_mesh_instance.visible = false
		return

	var eff_radius: float = base_rope_radius * lerpf(1.0, tension_thin_min_scale, clampf(tension_factor, 0.0, 1.0))
	_apply_material(color, emission_strength)
	_rope_mesh_instance.global_transform = Transform3D.IDENTITY
	_rope_mesh_instance.visible = true
	_emit_flat_tube(_immediate_mesh, points, eff_radius)


func render_cut_stub(exit_world: Vector3, boat: Boat, time_sec: float, rope_color: Color) -> void:
	if _immediate_mesh == null or _rope_mesh_instance == null:
		return
	_immediate_mesh.clear_surfaces()
	var segs: int = 6
	var pts := PackedVector3Array()
	pts.resize(segs + 1)
	var out_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
	if boat != null and is_instance_valid(boat):
		out_dir = -(boat.global_transform.basis.z.normalized())

	var sway_x: float = sin(time_sec * 1.9) * 0.025
	var sway_z: float = cos(time_sec * 1.4) * 0.02
	for i: int in range(segs + 1):
		var t: float = float(i) / float(segs)
		var drop: float = cut_stub_length * t * t
		var out_reach: float = cut_stub_length * 0.35 * t
		pts[i] = exit_world + out_dir * out_reach + Vector3(sway_x * t, -drop, sway_z * t)

	_apply_material(rope_color, 0.0)
	_rope_mesh_instance.global_transform = Transform3D.IDENTITY
	_rope_mesh_instance.visible = true
	_emit_flat_tube(_immediate_mesh, pts, base_rope_radius * 0.96)


func _apply_material(color: Color, emission_strength: float) -> void:
	if _material == null:
		return
	_material.albedo_color = color
	var clamped_e: float = clampf(emission_strength, 0.0, 0.45)
	_material.emission = color
	_material.emission_energy_multiplier = clamped_e


func _emit_flat_tube(target_mesh: ImmediateMesh, points: PackedVector3Array, radius: float) -> void:
	var count: int = points.size()
	if count < 2:
		return

	var sides: int = clampi(tube_sides, 5, 8)
	var ring_vertices := PackedVector3Array()
	ring_vertices.resize(count * sides)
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
			dir = Vector3.FORWARD
		else:
			dir = dir.normalized()

		var side_a: Vector3
		if i == 0 or prev_side_a.length_squared() <= 0.000001:
			var ref_up: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
			side_a = dir.cross(ref_up).normalized()
		else:
			side_a = prev_side_a - dir * prev_side_a.dot(dir)
			if side_a.length_squared() <= 0.000001:
				var fallback_up: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
				side_a = dir.cross(fallback_up)
			side_a = side_a.normalized()

		var side_b: Vector3 = dir.cross(side_a).normalized()
		prev_side_a = side_a

		var base_idx: int = i * sides
		for k: int in range(sides):
			var angle: float = (float(k) + 0.5) * (TAU / float(sides))
			ring_vertices[base_idx + k] = points[i] + (side_a * cos(angle) + side_b * sin(angle)) * radius

	target_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(count - 1):
		var ra: int = i * sides
		var rb: int = (i + 1) * sides
		var center_mid: Vector3 = (points[i] + points[i + 1]) * 0.5
		for k: int in range(sides):
			var kn: int = (k + 1) % sides
			var v00: Vector3 = ring_vertices[ra + k]
			var v01: Vector3 = ring_vertices[ra + kn]
			var v10: Vector3 = ring_vertices[rb + k]
			var v11: Vector3 = ring_vertices[rb + kn]

			var quad_mid: Vector3 = (v00 + v01 + v10 + v11) * 0.25
			var n0: Vector3 = (v10 - v00).cross(v11 - v00)
			if n0.dot(quad_mid - center_mid) >= 0.0:
				var fn0: Vector3 = n0.normalized() if n0.length_squared() > 0.0000001 else Vector3.UP
				target_mesh.surface_set_normal(fn0)
				target_mesh.surface_add_vertex(v00)
				target_mesh.surface_add_vertex(v10)
				target_mesh.surface_add_vertex(v11)

				var n1: Vector3 = (v11 - v00).cross(v01 - v00)
				var fn1: Vector3 = n1.normalized() if n1.length_squared() > 0.0000001 else fn0
				target_mesh.surface_set_normal(fn1)
				target_mesh.surface_add_vertex(v00)
				target_mesh.surface_add_vertex(v11)
				target_mesh.surface_add_vertex(v01)
			else:
				var fn0_f: Vector3 = (-n0).normalized() if n0.length_squared() > 0.0000001 else Vector3.UP
				target_mesh.surface_set_normal(fn0_f)
				target_mesh.surface_add_vertex(v00)
				target_mesh.surface_add_vertex(v11)
				target_mesh.surface_add_vertex(v10)

				var n1_f: Vector3 = (v01 - v00).cross(v11 - v00)
				var fn1_f: Vector3 = n1_f.normalized() if n1_f.length_squared() > 0.0000001 else fn0_f
				target_mesh.surface_set_normal(fn1_f)
				target_mesh.surface_add_vertex(v00)
				target_mesh.surface_add_vertex(v01)
				target_mesh.surface_add_vertex(v11)
	target_mesh.surface_end()


func _measure_polyline_length(waypoints: PackedVector3Array) -> float:
	var total: float = 0.0
	for i: int in range(1, waypoints.size()):
		total += waypoints[i - 1].distance_to(waypoints[i])
	return total


func _sample_polyline(waypoints: PackedVector3Array, count: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(count)
	if waypoints.size() < 2:
		var fallback: Vector3 = waypoints[0] if waypoints.size() == 1 else Vector3.ZERO
		for i: int in range(count):
			out[i] = fallback
		return out

	var cum_len := PackedFloat32Array()
	cum_len.resize(waypoints.size())
	cum_len[0] = 0.0
	for i: int in range(1, waypoints.size()):
		cum_len[i] = cum_len[i - 1] + waypoints[i - 1].distance_to(waypoints[i])

	var total_len: float = cum_len[waypoints.size() - 1]
	if total_len <= 0.0001:
		for i: int in range(count):
			out[i] = waypoints[0]
		return out

	var seg_idx: int = 0
	for i: int in range(count):
		var target_d: float = (float(i) / float(count - 1)) * total_len
		while seg_idx < waypoints.size() - 2 and cum_len[seg_idx + 1] < target_d:
			seg_idx += 1
		var seg_start_d: float = cum_len[seg_idx]
		var seg_end_d: float = cum_len[seg_idx + 1]
		var seg_t: float = clampf(
			(target_d - seg_start_d) / maxf(seg_end_d - seg_start_d, 0.0001),
			0.0,
			1.0
		)
		out[i] = waypoints[seg_idx].lerp(waypoints[seg_idx + 1], seg_t)
	return out
