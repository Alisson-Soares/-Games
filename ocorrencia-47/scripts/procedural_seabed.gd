extends StaticBody3D
class_name ProceduralSeabed

signal terrain_generated(seed_used: int, ratios: Dictionary, land_points: Array[Dictionary])

enum Biome {
	LAND,
	SHALLOW,
	OCEANIC,
	ABYSSAL,
}

enum ShallowTransitionType {
	CONTINUOUS,
	STEEP,
}

enum AbyssalFeatureType {
	CRATER,
	RAVINE,
}

@export_group("Seed & Area")
@export var terrain_seed: int = 4701:
	set(value):
		terrain_seed = value
		if is_inside_tree():
			generate()
@export var terrain_size: float = 304.0
@export var grid_resolution: int = 76
@export var chunk_grid_count: int = 4

@export_group("Land Points")
@export var land_point_count: int = 4
@export var min_land_point_distance: float = 95.0
@export var min_spawn_clearance: float = 52.0
@export var island_min_radius: float = 16.0
@export var island_max_radius: float = 25.0
@export var island_min_height: float = 6.0
@export var island_max_height: float = 13.5
@export var navigable_min_depth: float = 4.2

@export_group("Biome Raw Weights (Normalized to 100%)")
@export var shallow_weight_min: float = 0.20
@export var shallow_weight_max: float = 0.50
@export var oceanic_weight_min: float = 0.40
@export var oceanic_weight_max: float = 0.80
@export var abyssal_weight_min: float = 0.05
@export var abyssal_weight_max: float = 0.15

@export_group("Biome Depths")
@export var shallow_max_depth: float = 15.0
@export var oceanic_max_depth: float = 50.0
@export var abyssal_max_depth: float = 125.0

@export_group("Scene Integration")
@export var rescue_target: Node3D

var land_points: Array[Dictionary] = []
var biome_ratios: Dictionary = {"shallow": 0.35, "oceanic": 0.55, "abyssal": 0.10}
var abyssal_feature_type: AbyssalFeatureType = AbyssalFeatureType.CRATER

var _chunks_root: Node3D
var _chunk_colliders: Array[CollisionShape3D] = []
var _material: StandardMaterial3D
var _height_grid: PackedFloat32Array = PackedFloat32Array()
var _biome_grid: PackedByteArray = PackedByteArray()
var _steepness_grid: PackedFloat32Array = PackedFloat32Array()
var _abyssal_center: Vector2 = Vector2.ZERO
var _abyssal_dir: Vector2 = Vector2.RIGHT


static func compute_biome_ratios_for_seed(
	seed_value: int,
	s_min: float = 0.20,
	s_max: float = 0.50,
	o_min: float = 0.40,
	o_max: float = 0.80,
	a_min: float = 0.05,
	a_max: float = 0.15
) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed_value)
	var raw_s: float = rng.randf_range(s_min, s_max)
	var raw_o: float = rng.randf_range(o_min, o_max)
	var raw_a: float = rng.randf_range(a_min, a_max)
	var total: float = maxf(raw_s + raw_o + raw_a, 0.0001)
	return {
		"shallow": raw_s / total,
		"oceanic": raw_o / total,
		"abyssal": raw_a / total,
	}


func _ready() -> void:
	var legacy_mesh := get_node_or_null("SeabedMesh") as MeshInstance3D
	if legacy_mesh != null:
		legacy_mesh.queue_free()
	var legacy_col := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if legacy_col != null:
		legacy_col.queue_free()

	_chunks_root = get_node_or_null("Chunks") as Node3D
	if _chunks_root == null:
		_chunks_root = Node3D.new()
		_chunks_root.name = "Chunks"
		add_child(_chunks_root)

	if rescue_target == null:
		rescue_target = get_node_or_null("../RescueTarget") as Node3D

	_material = StandardMaterial3D.new()
	_material.vertex_color_use_as_albedo = true
	_material.roughness = 0.92
	_material.metallic = 0.0

	var settings: Node = get_node_or_null("/root/GameSettings")
	if settings != null:
		if settings.has_method("get_terrain_seed"):
			terrain_seed = int(settings.get_terrain_seed())
		if settings.has_signal("terrain_regenerate_requested") and not settings.terrain_regenerate_requested.is_connected(_on_regenerate_requested):
			settings.terrain_regenerate_requested.connect(_on_regenerate_requested)

	generate()


func _on_regenerate_requested(new_seed: int) -> void:
	if new_seed == terrain_seed:
		generate()
	else:
		terrain_seed = new_seed


func generate() -> void:
	var res: int = maxi(grid_resolution, 16)
	var vert_side: int = res + 1
	var vert_count: int = vert_side * vert_side
	var half_size: float = terrain_size * 0.5
	var cell_size: float = terrain_size / float(res)

	var rng := RandomNumberGenerator.new()
	rng.seed = int(terrain_seed)

	# 1. Sample raw biome weights in allowed intervals and normalize to 100%
	var raw_s: float = rng.randf_range(shallow_weight_min, shallow_weight_max)
	var raw_o: float = rng.randf_range(oceanic_weight_min, oceanic_weight_max)
	var raw_a: float = rng.randf_range(abyssal_weight_min, abyssal_weight_max)
	var raw_sum: float = maxf(raw_s + raw_o + raw_a, 0.0001)
	var shallow_ratio: float = raw_s / raw_sum
	var oceanic_ratio: float = raw_o / raw_sum
	var abyssal_ratio: float = raw_a / raw_sum
	biome_ratios = {
		"shallow": shallow_ratio,
		"oceanic": oceanic_ratio,
		"abyssal": abyssal_ratio,
	}

	# 2. Generate limited land points with minimum navigable spacing & transition types
	_generate_land_points(rng, half_size)

	abyssal_feature_type = AbyssalFeatureType.CRATER if rng.randf() < 0.5 else AbyssalFeatureType.RAVINE
	var ravine_angle: float = rng.randf_range(0.0, TAU)
	_abyssal_dir = Vector2(cos(ravine_angle), sin(ravine_angle)).normalized()

	# 3. Configure deterministic noise layers (pure heightfield, zero closed tunnels)
	var warp_noise := FastNoiseLite.new()
	warp_noise.seed = rng.randi()
	warp_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	warp_noise.frequency = 0.011
	warp_noise.fractal_octaves = 2

	var shallow_noise := FastNoiseLite.new()
	shallow_noise.seed = rng.randi()
	shallow_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	shallow_noise.frequency = 0.024
	shallow_noise.fractal_octaves = 3

	var oceanic_noise := FastNoiseLite.new()
	oceanic_noise.seed = rng.randi()
	oceanic_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	oceanic_noise.frequency = 0.030
	oceanic_noise.fractal_octaves = 4

	var oceanic_ridge_noise := FastNoiseLite.new()
	oceanic_ridge_noise.seed = rng.randi()
	oceanic_ridge_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	oceanic_ridge_noise.frequency = 0.018
	oceanic_ridge_noise.fractal_octaves = 2

	var abyssal_noise := FastNoiseLite.new()
	abyssal_noise.seed = rng.randi()
	abyssal_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	abyssal_noise.frequency = 0.017
	abyssal_noise.fractal_octaves = 3

	# 4. Pass 1: Evaluate island influence, depth_score, transition steepness, and abyssal center
	var island_heights := PackedFloat32Array()
	island_heights.resize(vert_count)
	var depth_scores := PackedFloat32Array()
	depth_scores.resize(vert_count)
	_steepness_grid.resize(vert_count)
	var submerged_scores: Array[float] = []

	var best_score: float = -99999.0
	_abyssal_center = Vector2(0.0, 50.0)

	for gz in range(vert_side):
		var wz: float = -half_size + float(gz) * cell_size
		for gx in range(vert_side):
			var wx: float = -half_size + float(gx) * cell_size
			var idx: int = gz * vert_side + gx
			var pos_xz := Vector2(wx, wz)

			var warp_val: float = warp_noise.get_noise_2d(wx, wz)
			var best_island_y: float = -1000.0
			var min_shore_dist: float = 99999.0
			var steep_accum: float = 0.0
			var weight_accum: float = 0.0

			for lp in land_points:
				var lp_pos: Vector2 = lp["pos"]
				var lp_rad: float = lp["radius"]
				var lp_peak: float = lp["peak_height"]
				var lp_steep: float = 1.0 if int(lp["transition_type"]) == ShallowTransitionType.STEEP else 0.0

				var d: float = pos_xz.distance_to(lp_pos)
				var eff_rad: float = lp_rad * (1.0 + warp_val * 0.20)
				min_shore_dist = minf(min_shore_dist, d - eff_rad)

				var w_inv: float = 1.0 / maxf(d * d, 100.0)
				steep_accum += lp_steep * w_inv
				weight_accum += w_inv

				if d < eff_rad:
					var u: float = clampf(1.0 - d / maxf(eff_rad, 0.1), 0.0, 1.0)
					var dome: float = pow(u, 1.25)
					var h_land: float = lerpf(-navigable_min_depth, lp_peak, dome) + shallow_noise.get_noise_2d(wx, wz) * (1.4 * u)
					best_island_y = maxf(best_island_y, h_land)

			island_heights[idx] = best_island_y if best_island_y > -navigable_min_depth else -999.0
			_steepness_grid[idx] = steep_accum / maxf(weight_accum, 0.00001)

			var score: float = min_shore_dist + warp_val * 14.0
			depth_scores[idx] = score
			if island_heights[idx] <= 0.0:
				submerged_scores.append(score)
				if score > best_score:
					best_score = score
					_abyssal_center = pos_xz

	submerged_scores.sort()
	var sub_count: int = submerged_scores.size()
	var shallow_cut: float = 25.0
	var oceanic_cut: float = 75.0
	var max_score: float = 120.0
	if sub_count > 4:
		var s_idx: int = clampi(int(roundf(shallow_ratio * float(sub_count - 1))), 0, sub_count - 1)
		var o_idx: int = clampi(int(roundf((shallow_ratio + oceanic_ratio) * float(sub_count - 1))), s_idx, sub_count - 1)
		shallow_cut = submerged_scores[s_idx]
		oceanic_cut = submerged_scores[o_idx]
		max_score = maxf(submerged_scores[sub_count - 1], oceanic_cut + 1.0)

	# 5. Pass 2: Compute final seabed height (0-15m / 15-50m / 50-125m) & biome tag
	_height_grid.resize(vert_count)
	_biome_grid.resize(vert_count)
	var target_pocket := Vector2(7.5, 2.0)
	var min_score: float = submerged_scores[0] if sub_count > 0 else 0.0

	for gz in range(vert_side):
		var wz: float = -half_size + float(gz) * cell_size
		for gx in range(vert_side):
			var wx: float = -half_size + float(gx) * cell_size
			var idx: int = gz * vert_side + gx

			var isl_h: float = island_heights[idx]
			if isl_h > 0.0:
				_height_grid[idx] = isl_h
				_biome_grid[idx] = Biome.LAND
				continue

			var score: float = depth_scores[idx]
			var steep_factor: float = _steepness_grid[idx]

			# Águas Rasas (0-15m): declínio suave próximo às ilhas/costas
			var s_t: float = clampf((score - min_score) / maxf(shallow_cut - min_score, 1.0), 0.0, 1.0)
			var h_shallow: float = lerpf(-navigable_min_depth, -shallow_max_depth, smoothstep(0.0, 1.0, s_t))
			h_shallow += shallow_noise.get_noise_2d(wx, wz) * 1.4
			h_shallow = clampf(h_shallow, -shallow_max_depth, -navigable_min_depth)

			# Águas Oceânicas (15-50m): relevo irregular com depressões/reentrâncias abertas
			var o_t: float = clampf((score - shallow_cut) / maxf(oceanic_cut - shallow_cut, 1.0), 0.0, 1.0)
			var ridge_abs: float = absf(oceanic_ridge_noise.get_noise_2d(wx, wz))
			var gully_carve: float = (1.0 - clampf(ridge_abs * 2.1, 0.0, 1.0)) * 9.5
			var h_oceanic: float = lerpf(-shallow_max_depth - 2.0, -oceanic_max_depth + 3.0, o_t)
			h_oceanic += oceanic_noise.get_noise_2d(wx, wz) * 6.5 - gully_carve
			h_oceanic = clampf(h_oceanic, -oceanic_max_depth, -shallow_max_depth)

			# Shallow -> Oceanic: 2 transition modes (continuous gradual vs. steep drop-off)
			var w_cont: float = smoothstep(shallow_cut - 14.0, shallow_cut + 14.0, score)
			var h_cont: float = lerpf(h_shallow, h_oceanic, w_cont)

			var w_steep: float = smoothstep(shallow_cut - 2.5, shallow_cut + 2.5, score)
			var steep_drop_target: float = clampf(h_oceanic - 11.0, -oceanic_max_depth, -shallow_max_depth - 3.5)
			var h_steep: float = lerpf(h_shallow, steep_drop_target, w_steep)

			var final_h: float = lerpf(h_cont, h_steep, steep_factor)

			# Águas Abissais (50-125m): crateras ou ravinas largas que se afunilam
			var funnel_t: float = _evaluate_abyssal_funnel(Vector2(wx, wz), warp_noise.get_noise_2d(wx, wz))
			var a_quantile_t: float = clampf((score - oceanic_cut) / maxf(max_score - oceanic_cut, 1.0), 0.0, 1.0)
			var combined_abyss_t: float = clampf(maxf(funnel_t, pow(a_quantile_t, 1.45)), 0.0, 1.0)
			var h_abyssal: float = lerpf(-oceanic_max_depth, -abyssal_max_depth, combined_abyss_t)
			h_abyssal += abyssal_noise.get_noise_2d(wx, wz) * 4.5
			h_abyssal = clampf(h_abyssal, -abyssal_max_depth, -oceanic_max_depth)

			var w_abyss_rim: float = smoothstep(oceanic_cut - 5.0, oceanic_cut + 4.0, score)
			var w_abyss_funnel: float = smoothstep(0.05, 0.35, funnel_t)
			var w_abyssal: float = maxf(w_abyss_rim, w_abyss_funnel)
			final_h = lerpf(final_h, h_abyssal, w_abyssal)

			# Blend smoothly up into emerging island coastal skirts
			if isl_h > -navigable_min_depth:
				var skirt_t: float = clampf((isl_h + navigable_min_depth) / navigable_min_depth, 0.0, 1.0)
				final_h = lerpf(final_h, isl_h, skirt_t)
			else:
				final_h = minf(final_h, -navigable_min_depth)

			# Keep initial target pocket within Shallow prototype dive range (-10.5m .. -14.5m)
			var dist_to_pocket: float = Vector2(wx, wz).distance_to(target_pocket)
			if dist_to_pocket < 18.0:
				var p_blend: float = 1.0 - smoothstep(8.0, 18.0, dist_to_pocket)
				var safe_target_h: float = clampf(final_h, -14.5, -10.5)
				final_h = lerpf(final_h, safe_target_h, p_blend)

			_height_grid[idx] = final_h
			_biome_grid[idx] = _classify_depth_biome(final_h)

	# 6. Pass 3: Build chunked faceted low-poly ArrayMeshes & direct static CollisionShape3Ds
	_rebuild_chunks(res, vert_side, half_size, cell_size)

	# 7. Snap RescueTarget onto generated floor
	if rescue_target != null:
		var tx: float = rescue_target.global_position.x
		var tz: float = rescue_target.global_position.z
		rescue_target.global_position.y = get_height_at(tx, tz) + 0.42

	terrain_generated.emit(terrain_seed, biome_ratios, land_points)
	print(
		"[ProceduralSeabed] Seed=%d | Ilhas=%d | Rasas=%.1f%% Oceânicas=%.1f%% Abissais=%.1f%% | Fossa=%s" % [
			terrain_seed,
			land_points.size(),
			shallow_ratio * 100.0,
			oceanic_ratio * 100.0,
			abyssal_ratio * 100.0,
			"Cratera" if abyssal_feature_type == AbyssalFeatureType.CRATER else "Ravina",
		]
	)


func _evaluate_abyssal_funnel(pos_xz: Vector2, warp_val: float) -> float:
	var rel: Vector2 = pos_xz - _abyssal_center
	if abyssal_feature_type == AbyssalFeatureType.CRATER:
		var rim_radius: float = 42.0 * (1.0 + warp_val * 0.16)
		var r: float = rel.length()
		if r >= rim_radius:
			return 0.0
		var u: float = clampf(1.0 - r / maxf(rim_radius, 1.0), 0.0, 1.0)
		return pow(u, 1.65)
	else:
		var tangent := Vector2(-_abyssal_dir.y, _abyssal_dir.x)
		var along: float = absf(rel.dot(_abyssal_dir))
		var perp: float = absf(rel.dot(tangent))
		var half_len: float = 58.0
		if along >= half_len:
			return 0.0
		var len_t: float = clampf(1.0 - along / half_len, 0.0, 1.0)
		var rim_half_width: float = (28.0 + warp_val * 6.0) * lerpf(0.35, 1.0, len_t)
		if perp >= rim_half_width:
			return 0.0
		var w_t: float = clampf(1.0 - perp / maxf(rim_half_width, 1.0), 0.0, 1.0)
		return pow(w_t, 1.75) * smoothstep(0.0, 0.4, len_t)


func _classify_depth_biome(height_y: float) -> Biome:
	if height_y > 0.0:
		return Biome.LAND
	var depth: float = -height_y
	if depth <= shallow_max_depth:
		return Biome.SHALLOW
	if depth <= oceanic_max_depth:
		return Biome.OCEANIC
	return Biome.ABYSSAL


func _generate_land_points(rng: RandomNumberGenerator, half_size: float) -> void:
	land_points.clear()
	var margin: float = 36.0
	var min_coord: float = -half_size + margin
	var max_coord: float = half_size - margin
	var buoy_pos := Vector2(0.0, -55.0)
	var target_pos := Vector2(7.5, 2.0)

	for i in range(maxi(land_point_count, 0)):
		var placed: bool = false
		var req_dist: float = min_land_point_distance
		for attempt in range(180):
			if attempt == 90:
				req_dist = min_land_point_distance * 0.80
			elif attempt == 140:
				req_dist = min_land_point_distance * 0.65

			var candidate := Vector2(rng.randf_range(min_coord, max_coord), rng.randf_range(min_coord, max_coord))
			if candidate.length() < min_spawn_clearance:
				continue
			if candidate.distance_to(target_pos) < min_spawn_clearance:
				continue
			if candidate.distance_to(buoy_pos) < 38.0:
				continue

			var too_close: bool = false
			for existing in land_points:
				var ep: Vector2 = existing["pos"]
				if candidate.distance_to(ep) < req_dist:
					too_close = true
					break
			if too_close:
				continue

			var trans_type: int
			if i == 0:
				trans_type = ShallowTransitionType.CONTINUOUS
			elif i == 1:
				trans_type = ShallowTransitionType.STEEP
			else:
				trans_type = ShallowTransitionType.CONTINUOUS if rng.randf() < 0.5 else ShallowTransitionType.STEEP

			land_points.append({
				"pos": candidate,
				"radius": rng.randf_range(island_min_radius, island_max_radius),
				"peak_height": rng.randf_range(island_min_height, island_max_height),
				"transition_type": trans_type,
			})
			placed = true
			break

		if not placed:
			break


func _rebuild_chunks(res: int, vert_side: int, half_size: float, cell_size: float) -> void:
	if _chunks_root != null:
		for child in _chunks_root.get_children():
			child.queue_free()

	for col in _chunk_colliders:
		if is_instance_valid(col):
			col.queue_free()
	_chunk_colliders.clear()

	var chunks: int = maxi(chunk_grid_count, 1)
	var col_land_peak := Color(0.24, 0.34, 0.20, 1.0)
	var col_beach := Color(0.68, 0.62, 0.44, 1.0)
	var col_shallow := Color(0.22, 0.42, 0.36, 1.0)
	var col_oceanic := Color(0.11, 0.22, 0.28, 1.0)
	var col_abyssal := Color(0.03, 0.06, 0.11, 1.0)

	for cz in range(chunks):
		var gz_start: int = int(floorf(float(cz * res) / float(chunks)))
		var gz_end: int = int(floorf(float((cz + 1) * res) / float(chunks)))
		for cx in range(chunks):
			var gx_start: int = int(floorf(float(cx * res) / float(chunks)))
			var gx_end: int = int(floorf(float((cx + 1) * res) / float(chunks)))
			var cells_x: int = gx_end - gx_start
			var cells_z: int = gz_end - gz_start
			if cells_x <= 0 or cells_z <= 0:
				continue

			var tri_count: int = cells_x * cells_z * 2
			var vert_total: int = tri_count * 3
			var verts := PackedVector3Array()
			verts.resize(vert_total)
			var normals := PackedVector3Array()
			normals.resize(vert_total)
			var colors := PackedColorArray()
			colors.resize(vert_total)

			var write_idx: int = 0
			for gz in range(gz_start, gz_end):
				var z0: float = -half_size + float(gz) * cell_size
				var z1: float = z0 + cell_size
				for gx in range(gx_start, gx_end):
					var x0: float = -half_size + float(gx) * cell_size
					var x1: float = x0 + cell_size

					var i00: int = gz * vert_side + gx
					var i10: int = i00 + 1
					var i01: int = i00 + vert_side
					var i11: int = i01 + 1

					var p00 := Vector3(x0, _height_grid[i00], z0)
					var p10 := Vector3(x1, _height_grid[i10], z0)
					var p01 := Vector3(x0, _height_grid[i01], z1)
					var p11 := Vector3(x1, _height_grid[i11], z1)

					var b00: int = _biome_grid[i00]
					var b10: int = _biome_grid[i10]
					var b01: int = _biome_grid[i01]
					var b11: int = _biome_grid[i11]

					var n0: Vector3 = (p11 - p00).cross(p10 - p00).normalized()
					var c0: Color = _pick_face_color(
						(p00.y + p10.y + p11.y) / 3.0,
						maxi(b00, maxi(b10, b11)),
						col_land_peak, col_beach, col_shallow, col_oceanic, col_abyssal
					)
					verts[write_idx] = p00
					verts[write_idx + 1] = p10
					verts[write_idx + 2] = p11
					normals[write_idx] = n0
					normals[write_idx + 1] = n0
					normals[write_idx + 2] = n0
					colors[write_idx] = c0
					colors[write_idx + 1] = c0
					colors[write_idx + 2] = c0
					write_idx += 3

					var n1: Vector3 = (p01 - p00).cross(p11 - p00).normalized()
					var c1: Color = _pick_face_color(
						(p00.y + p11.y + p01.y) / 3.0,
						maxi(b00, maxi(b11, b01)),
						col_land_peak, col_beach, col_shallow, col_oceanic, col_abyssal
					)
					verts[write_idx] = p00
					verts[write_idx + 1] = p11
					verts[write_idx + 2] = p01
					normals[write_idx] = n1
					normals[write_idx + 1] = n1
					normals[write_idx + 2] = n1
					colors[write_idx] = c1
					colors[write_idx + 1] = c1
					colors[write_idx + 2] = c1
					write_idx += 3

			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_COLOR] = colors

			var chunk_mesh := ArrayMesh.new()
			chunk_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

			var mesh_inst := MeshInstance3D.new()
			mesh_inst.name = "Chunk_%d_%d" % [cx, cz]
			mesh_inst.mesh = chunk_mesh
			mesh_inst.material_override = _material
			_chunks_root.add_child(mesh_inst)

			var col_shape := CollisionShape3D.new()
			col_shape.name = "ChunkCol_%d_%d" % [cx, cz]
			var concave := ConcavePolygonShape3D.new()
			concave.set_faces(verts)
			col_shape.shape = concave
			add_child(col_shape)
			_chunk_colliders.append(col_shape)


func _pick_face_color(
	avg_y: float,
	biome_hint: int,
	col_land_peak: Color,
	col_beach: Color,
	col_shallow: Color,
	col_oceanic: Color,
	col_abyssal: Color
) -> Color:
	if avg_y > 1.8:
		return col_land_peak
	if avg_y > -1.2:
		return col_beach
	match biome_hint:
		Biome.ABYSSAL:
			return col_abyssal
		Biome.OCEANIC:
			return col_oceanic
		_:
			return col_shallow


func get_height_at(world_x: float, world_z: float) -> float:
	if _height_grid.is_empty():
		return -12.0
	var res: int = maxi(grid_resolution, 16)
	var vert_side: int = res + 1
	var half_size: float = terrain_size * 0.5
	var cell_size: float = terrain_size / float(res)

	var fx: float = clampf((world_x + half_size) / cell_size, 0.0, float(res) - 0.001)
	var fz: float = clampf((world_z + half_size) / cell_size, 0.0, float(res) - 0.001)
	var gx: int = int(floorf(fx))
	var gz: int = int(floorf(gz_clamp(fz, res)))
	var tx: float = fx - float(gx)
	var tz: float = fz - float(gz)

	var i00: int = gz * vert_side + gx
	var i10: int = i00 + 1
	var i01: int = i00 + vert_side
	var i11: int = i01 + 1

	var h0: float = lerpf(_height_grid[i00], _height_grid[i10], tx)
	var h1: float = lerpf(_height_grid[i01], _height_grid[i11], tx)
	return lerpf(h0, h1, tz)


func gz_clamp(fz: float, res: int) -> float:
	return clampf(fz, 0.0, float(res) - 0.001)


func get_biome_at(world_x: float, world_z: float) -> Biome:
	return _classify_depth_biome(get_height_at(world_x, world_z))


func get_biome_display_name(biome: Biome) -> String:
	match biome:
		Biome.LAND:
			return "Costa / Ilha"
		Biome.SHALLOW:
			return "Águas Rasas (0–15 m)"
		Biome.OCEANIC:
			return "Águas Oceânicas (15–50 m)"
		Biome.ABYSSAL:
			return "Águas Abissais (50–125 m)"
		_:
			return "Desconhecido"


func get_transition_info_at(world_x: float, world_z: float) -> String:
	var biome: Biome = get_biome_at(world_x, world_z)
	if biome == Biome.ABYSSAL:
		return "Fossa: Cratera afunilada" if abyssal_feature_type == AbyssalFeatureType.CRATER else "Fossa: Ravina afunilada"

	if _steepness_grid.is_empty():
		return ""
	var res: int = maxi(grid_resolution, 16)
	var vert_side: int = res + 1
	var half_size: float = terrain_size * 0.5
	var cell_size: float = terrain_size / float(res)
	var gx: int = clampi(int(roundf((world_x + half_size) / cell_size)), 0, res)
	var gz: int = clampi(int(roundf((world_z + half_size) / cell_size)), 0, res)
	var steep: float = _steepness_grid[gz * vert_side + gx]
	return "Raso→Oceânico: Acentuada" if steep >= 0.5 else "Raso→Oceânico: Contínua"
