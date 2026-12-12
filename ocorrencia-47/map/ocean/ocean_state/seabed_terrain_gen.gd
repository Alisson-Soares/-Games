@tool
class_name SeabedTerrainGen
extends LiteTerrainGen
## Gerador procedural determinístico (por seed) do fundo do mar com 3 biomas normalizados.
## Após begin_sampling(), todos os campos são somente leitura para uso seguro no WorkerThreadPool.

const SHALLOW_MAX_DEPTH: float = 15.0
const OCEANIC_MAX_DEPTH: float = 50.0
const ABYSSAL_MAX_DEPTH: float = 125.0

var operational_radius: float = 280.0
var min_navigable_channel_depth: float = 4.5
var min_island_spacing: float = 108.0
var min_islands: int = 4
var max_islands: int = 6
var min_abyssal_features: int = 2
var max_abyssal_features: int = 3

var raw_shallow: float = 35.0
var raw_oceanic: float = 55.0
var raw_abyssal: float = 10.0
var raw_sum: float = 100.0

var norm_shallow: float = 0.35
var norm_oceanic: float = 0.55
var norm_abyssal: float = 0.10

var measured_shallow: float = 0.35
var measured_oceanic: float = 0.55
var measured_abyssal: float = 0.10

var shallow_threshold: float = 0.38
var oceanic_threshold: float = 0.82

var islands_data: Array[Dictionary] = []
var abyssal_features_data: Array[Dictionary] = []

var _seabed_biomes: SeabedBiomes = null

# Dados empacotados imutáveis para acesso rápido em threads de chunks.
var _island_centers: PackedVector2Array = PackedVector2Array()
var _island_coast_radii: PackedFloat32Array = PackedFloat32Array()
var _island_shelf_radii: PackedFloat32Array = PackedFloat32Array()
var _island_peak_heights: PackedFloat32Array = PackedFloat32Array()
var _island_transitions: PackedInt32Array = PackedInt32Array()
var _island_phases: PackedFloat32Array = PackedFloat32Array()

var _abyss_centers: PackedVector2Array = PackedVector2Array()
var _abyss_axes: PackedVector2Array = PackedVector2Array()
var _abyss_half_lengths: PackedFloat32Array = PackedFloat32Array()
var _abyss_mouth_radii: PackedFloat32Array = PackedFloat32Array()
var _abyss_throat_radii: PackedFloat32Array = PackedFloat32Array()
var _abyss_is_ravine: PackedInt32Array = PackedInt32Array()

# Camadas de ruído FastNoiseLite inicializadas uma única vez em begin_sampling().
var _coast_warp_noise: FastNoiseLite = null
var _basin_noise: FastNoiseLite = null
var _shallow_noise: FastNoiseLite = null
var _oceanic_macro_noise: FastNoiseLite = null
var _oceanic_canyon_noise: FastNoiseLite = null
var _oceanic_pit_noise: FastNoiseLite = null
var _abyss_detail_noise: FastNoiseLite = null
var _island_detail_noise: FastNoiseLite = null
var _funnel_warp_noise: FastNoiseLite = null


func begin_sampling(b: TerrainBiomes) -> void:
	if b is SeabedBiomes:
		_seabed_biomes = b as SeabedBiomes
	else:
		_seabed_biomes = SeabedBiomes.new()
	_seabed_biomes.ensure_default_definitions()
	_gen_biomes = _seabed_biomes

	var rng := RandomNumberGenerator.new()
	rng.seed = gen_seed

	_roll_and_normalize_weights(rng)
	_build_noises()
	_generate_islands(rng)
	_generate_abyssal_features(rng)
	_calibrate_thresholds()


func _roll_and_normalize_weights(rng: RandomNumberGenerator) -> void:
	var def_s: SeabedBiomeDefinition = _seabed_biomes.get_definition(SeabedBiomes.PrimaryBiome.SHALLOW)
	var def_o: SeabedBiomeDefinition = _seabed_biomes.get_definition(SeabedBiomes.PrimaryBiome.OCEANIC)
	var def_a: SeabedBiomeDefinition = _seabed_biomes.get_definition(SeabedBiomes.PrimaryBiome.ABYSSAL)

	var s_min: float = def_s.raw_weight_min if def_s != null else 20.0
	var s_max: float = def_s.raw_weight_max if def_s != null else 50.0
	var o_min: float = def_o.raw_weight_min if def_o != null else 40.0
	var o_max: float = def_o.raw_weight_max if def_o != null else 80.0
	var a_min: float = def_a.raw_weight_min if def_a != null else 5.0
	var a_max: float = def_a.raw_weight_max if def_a != null else 15.0

	raw_shallow = rng.randf_range(s_min, s_max)
	raw_oceanic = rng.randf_range(o_min, o_max)
	raw_abyssal = rng.randf_range(a_min, a_max)
	raw_sum = maxf(raw_shallow + raw_oceanic + raw_abyssal, 0.0001)

	norm_shallow = raw_shallow / raw_sum
	norm_oceanic = raw_oceanic / raw_sum
	norm_abyssal = maxf(1.0 - norm_shallow - norm_oceanic, 0.0)


func _build_noises() -> void:
	_coast_warp_noise = _make_noise(gen_seed + 11, 1.0 / 28.0, 2, 0.5)
	_basin_noise = _make_noise(gen_seed + 37, 1.0 / 165.0, 3, 0.48)
	_shallow_noise = _make_noise(gen_seed + 73, 1.0 / 26.0, 3, 0.45)
	_oceanic_macro_noise = _make_noise(gen_seed + 113, 1.0 / 72.0, 4, 0.48)
	_oceanic_canyon_noise = _make_noise(gen_seed + 157, 1.0 / 54.0, 3, 0.5)
	_oceanic_pit_noise = _make_noise(gen_seed + 199, 1.0 / 36.0, 2, 0.5)
	_abyss_detail_noise = _make_noise(gen_seed + 241, 1.0 / 22.0, 3, 0.5)
	_island_detail_noise = _make_noise(gen_seed + 293, 1.0 / 16.0, 3, 0.5)
	_funnel_warp_noise = _make_noise(gen_seed + 337, 1.0 / 48.0, 2, 0.5)


func _make_noise(seed_val: int, freq: float, octaves: int, gain: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_val
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	n.fractal_lacunarity = 2.0
	n.fractal_gain = gain
	n.frequency = freq
	return n


func _generate_islands(rng: RandomNumberGenerator) -> void:
	islands_data.clear()
	_island_centers.clear()
	_island_coast_radii.clear()
	_island_shelf_radii.clear()
	_island_peak_heights.clear()
	_island_transitions.clear()
	_island_phases.clear()

	var target_count: int = rng.randi_range(min_islands, max_islands)
	var placed_centers: Array[Vector2] = []
	var placed_radii: Array[float] = []

	# Ilha 0: referência costeira próxima à área inicial (0, 0), mantendo o centro navegável.
	var ang0: float = rng.randf_range(0.0, TAU)
	var coast0: float = rng.randf_range(17.0, 24.0)
	var dist0: float = coast0 + rng.randf_range(38.0, 52.0)
	var center0 := Vector2(cos(ang0), sin(ang0)) * dist0
	var trans0: int = rng.randi() % 2
	placed_centers.append(center0)
	placed_radii.append(coast0)
	_append_island(0, center0, coast0, rng.randf_range(10.0, 20.0), trans0, rng.randf_range(0.0, TAU))

	var max_r: float = maxf(operational_radius - 58.0, 120.0)
	for idx: int in range(1, target_count):
		var coast_r: float = rng.randf_range(15.0, 27.0)
		var best_center: Vector2 = Vector2.ZERO
		var found: bool = false

		for _attempt: int in range(96):
			var ang: float = rng.randf_range(0.0, TAU)
			var radial: float = rng.randf_range(78.0, max_r)
			var candidate := Vector2(cos(ang), sin(ang)) * radial
			if candidate.length() < coast_r + 44.0:
				continue
			if _passes_island_spacing(candidate, coast_r, placed_centers, placed_radii):
				best_center = candidate
				found = true
				break

		if not found:
			var fallback_clearance: float = -1.0
			for step_i: int in range(24):
				var ang_f: float = (TAU * float(step_i) / 24.0) + float(idx) * 0.41
				var candidate_f := Vector2(cos(ang_f), sin(ang_f)) * lerpf(115.0, max_r, 0.55)
				var min_d: float = INF
				for j: int in range(placed_centers.size()):
					min_d = minf(min_d, candidate_f.distance_to(placed_centers[j]) - coast_r - placed_radii[j])
				min_d = minf(min_d, candidate_f.length() - coast_r - 36.0)
				if min_d > fallback_clearance:
					fallback_clearance = min_d
					best_center = candidate_f

		# Garante presença dos dois tipos de transição (contínua e acentuada) no arquipélago.
		var trans: int = (1 - trans0) if idx == 1 else (rng.randi() % 2)
		placed_centers.append(best_center)
		placed_radii.append(coast_r)
		_append_island(idx, best_center, coast_r, rng.randf_range(9.0, 24.0), trans, rng.randf_range(0.0, TAU))


func _passes_island_spacing(
	candidate: Vector2,
	coast_r: float,
	existing_centers: Array[Vector2],
	existing_radii: Array[float]
) -> bool:
	for i: int in range(existing_centers.size()):
		var required_dist: float = maxf(min_island_spacing, coast_r + existing_radii[i] + 54.0)
		if candidate.distance_to(existing_centers[i]) < required_dist:
			return false
	return true


func _append_island(
	idx: int,
	center: Vector2,
	coast_r: float,
	peak_h: float,
	trans_type: int,
	phase: float
) -> void:
	var shelf_r: float = coast_r + (42.0 if trans_type == SeabedBiomes.ShallowTransitionType.STEEP else 68.0)
	_island_centers.append(center)
	_island_coast_radii.append(coast_r)
	_island_shelf_radii.append(shelf_r)
	_island_peak_heights.append(peak_h)
	_island_transitions.append(trans_type)
	_island_phases.append(phase)

	var trans_name: StringName = (
		&"steep"
		if trans_type == SeabedBiomes.ShallowTransitionType.STEEP
		else &"continuous"
	)
	islands_data.append({
		"id": idx,
		"position": Vector3(center.x, 0.0, center.y),
		"coast_radius": coast_r,
		"depth_influence_radius": shelf_r,
		"peak_height": peak_h,
		"transition_type": trans_name,
	})


func _generate_abyssal_features(rng: RandomNumberGenerator) -> void:
	abyssal_features_data.clear()
	_abyss_centers.clear()
	_abyss_axes.clear()
	_abyss_half_lengths.clear()
	_abyss_mouth_radii.clear()
	_abyss_throat_radii.clear()
	_abyss_is_ravine.clear()

	var count: int = rng.randi_range(min_abyssal_features, max_abyssal_features)
	var max_r: float = maxf(operational_radius - 45.0, 145.0)
	var min_r: float = minf(115.0, max_r - 20.0)

	for idx: int in range(count):
		var best_pos: Vector2 = Vector2.ZERO
		var best_score: float = -INF
		for _attempt: int in range(120):
			var ang: float = rng.randf_range(0.0, TAU)
			var dist: float = rng.randf_range(min_r, max_r)
			var candidate := Vector2(cos(ang), sin(ang)) * dist
			var island_clear: float = _min_coast_clearance(candidate)
			if island_clear < 68.0:
				continue
			var abyss_clear: float = INF
			for prev_c: Vector2 in _abyss_centers:
				abyss_clear = minf(abyss_clear, candidate.distance_to(prev_c))
			if abyss_clear < 95.0:
				continue
			var score: float = minf(island_clear, abyss_clear) + candidate.length() * 0.15
			if score > best_score:
				best_score = score
				best_pos = candidate

		if best_score <= -INF * 0.5:
			var fallback_ang: float = rng.randf_range(0.0, TAU)
			best_pos = Vector2(cos(fallback_ang), sin(fallback_ang)) * lerpf(min_r, max_r, 0.6)

		# Garante pelo menos 1 cratera e 1 ravina alongada por mapa.
		var is_ravine: int = 0 if idx == 0 else (1 if idx == 1 else rng.randi() % 2)
		var nearest_isl_dir: Vector2 = _direction_from_nearest_island(best_pos)
		var axis := Vector2(-nearest_isl_dir.y, nearest_isl_dir.x).rotated(rng.randf_range(-0.35, 0.35)).normalized()
		var half_len: float = rng.randf_range(26.0, 44.0) if is_ravine == 1 else 0.0
		var mouth_r: float = rng.randf_range(44.0, 58.0) if is_ravine == 1 else rng.randf_range(56.0, 76.0)
		var throat_r: float = rng.randf_range(10.0, 16.0) if is_ravine == 1 else rng.randf_range(14.0, 22.0)

		_abyss_centers.append(best_pos)
		_abyss_axes.append(axis)
		_abyss_half_lengths.append(half_len)
		_abyss_mouth_radii.append(mouth_r)
		_abyss_throat_radii.append(throat_r)
		_abyss_is_ravine.append(is_ravine)

		abyssal_features_data.append({
			"id": idx,
			"kind": &"ravine" if is_ravine == 1 else &"crater",
			"position": Vector3(best_pos.x, -ABYSSAL_MAX_DEPTH, best_pos.y),
			"axis": axis,
			"half_length": half_len,
			"mouth_radius": mouth_r,
			"throat_radius": throat_r,
		})


func _min_coast_clearance(p: Vector2) -> float:
	var min_d: float = INF
	for i: int in range(_island_centers.size()):
		var d: float = p.distance_to(_island_centers[i]) - _island_coast_radii[i]
		min_d = minf(min_d, d)
	return min_d


func _direction_from_nearest_island(p: Vector2) -> Vector2:
	var best_dir := Vector2.RIGHT
	var best_d: float = INF
	for i: int in range(_island_centers.size()):
		var diff: Vector2 = p - _island_centers[i]
		var d: float = diff.length()
		if d < best_d:
			best_d = d
			best_dir = diff / maxf(d, 0.001)
	return best_dir


func _calibrate_thresholds() -> void:
	var samples := PackedFloat32Array()
	var r_lim: float = operational_radius
	var r2_lim: float = r_lim * r_lim
	var step: float = 6.0

	var z: float = -r_lim
	while z <= r_lim:
		var x: float = -r_lim
		while x <= r_lim:
			if x * x + z * z <= r2_lim:
				var isl: Dictionary = _sample_islands(x, z)
				var d_min: float = isl["d_min"]
				if d_min > 0.0:
					samples.append(_compute_bathymetry_index(x, z, d_min))
			x += step
		z += step

	var n: int = samples.size()
	if n < 8:
		shallow_threshold = norm_shallow
		oceanic_threshold = norm_shallow + norm_oceanic
		measured_shallow = norm_shallow
		measured_oceanic = norm_oceanic
		measured_abyssal = norm_abyssal
		return

	samples.sort()
	var idx_s: int = clampi(int(round(norm_shallow * float(n - 1))), 1, n - 2)
	var idx_o: int = clampi(int(round((norm_shallow + norm_oceanic) * float(n - 1))), idx_s + 1, n - 1)
	shallow_threshold = samples[idx_s]
	oceanic_threshold = maxf(samples[idx_o], shallow_threshold + 0.01)

	var c_s: int = 0
	var c_o: int = 0
	var c_a: int = 0
	for b_val: float in samples:
		if b_val < shallow_threshold:
			c_s += 1
		elif b_val < oceanic_threshold:
			c_o += 1
		else:
			c_a += 1

	var inv_n: float = 1.0 / float(n)
	measured_shallow = float(c_s) * inv_n
	measured_oceanic = float(c_o) * inv_n
	measured_abyssal = float(c_a) * inv_n


func height_at(wx: float, wz: float) -> float:
	if flat:
		return flat_y
	if _island_centers.is_empty() or _basin_noise == null:
		return -10.0

	var isl: Dictionary = _sample_islands(wx, wz)
	var d_min: float = isl["d_min"]

	if d_min <= 0.0:
		var eff_r: float = maxf(float(isl["eff_r"]), 1.0)
		var peak_h: float = float(isl["peak_h"])
		var inland: float = clampf(-d_min / eff_r, 0.0, 1.0)
		var crag: float = _island_detail_noise.get_noise_2d(wx, wz) * 3.8 * smoothstep(0.06, 0.55, inland)
		return maxf(pow(inland, 0.80) * peak_h + crag, 0.0)

	var b_idx: float = _compute_bathymetry_index(wx, wz, d_min)
	var steep_factor: float = float(isl["steep_factor"])
	var depth: float = 0.0

	if b_idx < shallow_threshold:
		var s_u: float = clampf(b_idx / maxf(shallow_threshold, 0.001), 0.0, 1.0)
		var shore_t: float = smoothstep(0.0, 9.5, d_min)
		var depth_cont: float = lerpf(1.2, SHALLOW_MAX_DEPTH, pow(s_u, 1.15))
		var depth_steep: float
		if s_u < 0.74:
			depth_steep = lerpf(1.2, 6.8, s_u / 0.74)
		else:
			depth_steep = lerpf(6.8, SHALLOW_MAX_DEPTH, smoothstep(0.74, 1.0, s_u))
		var base_s: float = lerpf(depth_cont, depth_steep, steep_factor)
		var relief_s: float = _shallow_noise.get_noise_2d(wx, wz) * 1.3 * sin(s_u * PI)
		depth = (base_s + relief_s) * shore_t
		var channel_t: float = smoothstep(6.0, 13.0, d_min)
		depth = maxf(depth, min_navigable_channel_depth * channel_t)
		depth = clampf(depth, 0.0, SHALLOW_MAX_DEPTH)
		return -depth

	if b_idx < oceanic_threshold:
		var o_u: float = clampf(
			(b_idx - shallow_threshold) / maxf(oceanic_threshold - shallow_threshold, 0.001),
			0.0,
			1.0
		)
		var base_cont: float = lerpf(SHALLOW_MAX_DEPTH, 35.0, pow(o_u, 0.90))
		var base_steep: float = (
			lerpf(SHALLOW_MAX_DEPTH, 26.5, smoothstep(0.0, 0.16, o_u))
			+ lerpf(0.0, 9.5, smoothstep(0.14, 0.72, o_u))
		)
		var base_o: float = lerpf(base_cont, base_steep, steep_factor)

		# Boca larga de crateras e ravinas afunilando rumo às Águas Abissais.
		var rim_t: float = pow(smoothstep(0.66, 1.0, o_u), 1.6)
		base_o = lerpf(base_o, OCEANIC_MAX_DEPTH, rim_t)

		var env: float = smoothstep(0.0, 0.14, o_u) * (1.0 - smoothstep(0.84, 1.0, o_u))
		var macro: float = _oceanic_macro_noise.get_noise_2d(wx, wz) * 6.0 * env
		var canyon_raw: float = 1.0 - absf(_oceanic_canyon_noise.get_noise_2d(wx, wz))
		var canyon_cut: float = smoothstep(0.55, 0.95, canyon_raw * canyon_raw) * 10.5 * env
		var pit_cut: float = maxf(-_oceanic_pit_noise.get_noise_2d(wx, wz), 0.0) * 5.5 * env
		depth = clampf(base_o + macro + canyon_cut + pit_cut, SHALLOW_MAX_DEPTH, OCEANIC_MAX_DEPTH)
		return -depth

	var a_u: float = clampf(
		(b_idx - oceanic_threshold) / maxf(1.0 - oceanic_threshold, 0.001),
		0.0,
		1.0
	)
	var throat: float = _sample_abyssal_throat(wx, wz, d_min)
	var funnel_t: float = clampf(
		pow(a_u, 0.78) * 0.74 + throat * 0.36 * smoothstep(0.0, 0.22, a_u),
		0.0,
		1.0
	)
	var wall_crag: float = (
		_abyss_detail_noise.get_noise_2d(wx, wz)
		* 4.0
		* smoothstep(0.0, 0.18, a_u)
		* (1.0 - smoothstep(0.88, 1.0, a_u))
	)
	depth = clampf(
		OCEANIC_MAX_DEPTH + funnel_t * (ABYSSAL_MAX_DEPTH - OCEANIC_MAX_DEPTH) + wall_crag,
		OCEANIC_MAX_DEPTH,
		ABYSSAL_MAX_DEPTH
	)
	return -depth


func sample_grid(ox: float, oz: float, n: int, step: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n * n)
	if flat:
		out.fill(flat_y)
		return out
	for j: int in range(n):
		var wz: float = oz + float(j) * step
		var row: int = j * n
		for i: int in range(n):
			out[row + i] = height_at(ox + float(i) * step, wz)
	return out


func biome_weights_color_at(wx: float, wz: float) -> Color:
	if _island_centers.is_empty() or _basin_noise == null:
		return Color(1.0, 0.0, 0.0, 0.0)

	var isl: Dictionary = _sample_islands(wx, wz)
	var d_min: float = isl["d_min"]
	var land_w: float = 1.0 - smoothstep(-1.5, 1.5, d_min)
	var b_idx: float = _compute_bathymetry_index(wx, wz, maxf(d_min, 0.0))

	var band_s: float = 0.032
	var band_o: float = 0.032
	var to_oceanic: float = smoothstep(shallow_threshold - band_s, shallow_threshold + band_s, b_idx)
	var to_abyssal: float = smoothstep(oceanic_threshold - band_o, oceanic_threshold + band_o, b_idx)

	var w_shallow: float = 1.0 - to_oceanic
	var w_oceanic: float = to_oceanic * (1.0 - to_abyssal)
	var w_abyssal: float = to_abyssal

	return Color(w_shallow, w_oceanic, w_abyssal, land_w)


func query_point(wx: float, wz: float) -> Dictionary:
	var y: float = height_at(wx, wz)
	var depth: float = maxf(-y, 0.0)
	var isl: Dictionary = _sample_islands(wx, wz)
	var d_min: float = isl["d_min"]
	var b_idx: float = _compute_bathymetry_index(wx, wz, maxf(d_min, 0.0))

	var biome: SeabedBiomes.PrimaryBiome = SeabedBiomes.PrimaryBiome.SHALLOW
	if d_min <= 0.0:
		biome = SeabedBiomes.PrimaryBiome.LAND
	elif b_idx < shallow_threshold:
		biome = SeabedBiomes.PrimaryBiome.SHALLOW
	elif b_idx < oceanic_threshold:
		biome = SeabedBiomes.PrimaryBiome.OCEANIC
	else:
		biome = SeabedBiomes.PrimaryBiome.ABYSSAL

	var nearest_idx: int = int(isl["nearest_idx"])
	var trans_name: StringName = &"continuous"
	if nearest_idx >= 0 and nearest_idx < _island_transitions.size():
		if _island_transitions[nearest_idx] == SeabedBiomes.ShallowTransitionType.STEEP:
			trans_name = &"steep"

	var sub_id: StringName = (
		_seabed_biomes.resolve_sub_biome_id(biome, Vector2(wx, wz), depth)
		if _seabed_biomes != null
		else &""
	)

	return {
		"height": y,
		"depth": depth,
		"biome": biome,
		"biome_id": SeabedBiomes.get_biome_id(biome),
		"biome_name": SeabedBiomes.get_biome_display_name(biome),
		"sub_biome_id": sub_id,
		"nearest_island_distance": d_min,
		"shallow_transition": trans_name,
		"bathymetry_index": b_idx,
		"navigable": d_min > 0.0 and y <= -1.8,
	}


func get_proportions_summary() -> Dictionary:
	return {
		"seed": gen_seed,
		"operational_radius": operational_radius,
		"raw": {
			"shallow": raw_shallow,
			"oceanic": raw_oceanic,
			"abyssal": raw_abyssal,
			"sum": raw_sum,
		},
		"normalized": {
			"shallow": norm_shallow,
			"oceanic": norm_oceanic,
			"abyssal": norm_abyssal,
			"sum": norm_shallow + norm_oceanic + norm_abyssal,
		},
		"measured": {
			"shallow": measured_shallow,
			"oceanic": measured_oceanic,
			"abyssal": measured_abyssal,
			"sum": measured_shallow + measured_oceanic + measured_abyssal,
		},
		"thresholds": {
			"shallow_max": shallow_threshold,
			"oceanic_max": oceanic_threshold,
		},
		"island_count": islands_data.size(),
		"abyssal_feature_count": abyssal_features_data.size(),
	}


func _sample_islands(wx: float, wz: float) -> Dictionary:
	var d_min: float = INF
	var nearest_idx: int = -1
	var eff_r_best: float = 20.0
	var peak_h_best: float = 12.0
	var steep_num: float = 0.0
	var steep_den: float = 0.0

	var count: int = _island_centers.size()
	for i: int in range(count):
		var c: Vector2 = _island_centers[i]
		var dx: float = wx - c.x
		var dz: float = wz - c.y
		var dist: float = sqrt(dx * dx + dz * dz)
		var phase: float = _island_phases[i]
		var ang: float = atan2(dz, dx) + phase
		var warp_n: float = _coast_warp_noise.get_noise_2d(
			cos(ang) * 20.0 + float(i) * 37.0,
			sin(ang) * 20.0
		)
		var eff_r: float = _island_coast_radii[i] * (1.0 + 0.16 * warp_n + 0.08 * sin(ang * 3.0 + phase))
		var d_i: float = dist - eff_r
		if d_i < d_min:
			d_min = d_i
			nearest_idx = i
			eff_r_best = eff_r
			peak_h_best = _island_peak_heights[i]

		var w: float = 1.0 / pow(maxf(d_i + 12.0, 1.0), 2.5)
		var is_steep: float = 1.0 if _island_transitions[i] == SeabedBiomes.ShallowTransitionType.STEEP else 0.0
		steep_num += w * is_steep
		steep_den += w

	return {
		"d_min": d_min,
		"nearest_idx": nearest_idx,
		"eff_r": eff_r_best,
		"peak_h": peak_h_best,
		"steep_factor": steep_num / maxf(steep_den, 0.0001),
	}


func _compute_bathymetry_index(wx: float, wz: float, d_min: float) -> float:
	var u_coast: float = 1.0 - exp(-maxf(d_min, 0.0) / 76.0)
	var n_basin: float = (_basin_noise.get_noise_2d(wx, wz) + 1.0) * 0.5
	var a_abyss: float = _sample_abyssal_attractor(wx, wz, d_min)
	var b_idx: float = clampf(u_coast * 0.54 + n_basin * 0.20 + a_abyss * 0.48, 0.0, 1.0)

	var radial: float = sqrt(wx * wx + wz * wz)
	if radial > operational_radius:
		var rim_t: float = smoothstep(operational_radius, operational_radius + 80.0, radial)
		var outer_target: float = clampf(oceanic_threshold + 0.12, 0.72, 0.92)
		b_idx = lerpf(b_idx, outer_target, rim_t)
	return b_idx


func _sample_abyssal_attractor(wx: float, wz: float, d_min: float) -> float:
	var coast_clear: float = smoothstep(22.0, 56.0, d_min)
	if coast_clear <= 0.001 or _abyss_centers.is_empty():
		return 0.0

	var warp_x: float = _funnel_warp_noise.get_noise_2d(wx, wz) * 8.0
	var warp_z: float = _funnel_warp_noise.get_noise_2d(wx + 97.3, wz - 51.7) * 8.0
	var p := Vector2(wx + warp_x, wz + warp_z)

	var best_pull: float = 0.0
	for i: int in range(_abyss_centers.size()):
		var dist: float = _feature_distance(p, i)
		var mouth_r: float = _abyss_mouth_radii[i]
		if dist >= mouth_r:
			continue
		var pull: float = pow(clampf(1.0 - dist / mouth_r, 0.0, 1.0), 1.35)
		best_pull = maxf(best_pull, pull)
	return best_pull * coast_clear


func _sample_abyssal_throat(wx: float, wz: float, d_min: float) -> float:
	var coast_clear: float = smoothstep(22.0, 56.0, d_min)
	if coast_clear <= 0.001 or _abyss_centers.is_empty():
		return 0.0

	var warp_x: float = _funnel_warp_noise.get_noise_2d(wx, wz) * 5.0
	var warp_z: float = _funnel_warp_noise.get_noise_2d(wx + 97.3, wz - 51.7) * 5.0
	var p := Vector2(wx + warp_x, wz + warp_z)

	var best_pull: float = 0.0
	for i: int in range(_abyss_centers.size()):
		var dist: float = _feature_distance(p, i)
		var throat_r: float = _abyss_throat_radii[i]
		if dist >= throat_r:
			continue
		var pull: float = pow(clampf(1.0 - dist / throat_r, 0.0, 1.0), 1.25)
		best_pull = maxf(best_pull, pull)
	return best_pull * coast_clear


func _feature_distance(p: Vector2, idx: int) -> float:
	var center: Vector2 = _abyss_centers[idx]
	if _abyss_is_ravine[idx] == 0:
		return p.distance_to(center)
	var axis: Vector2 = _abyss_axes[idx]
	var half_len: float = _abyss_half_lengths[idx]
	var rel: Vector2 = p - center
	var proj: float = clampf(rel.dot(axis), -half_len, half_len)
	return (rel - axis * proj).length()
