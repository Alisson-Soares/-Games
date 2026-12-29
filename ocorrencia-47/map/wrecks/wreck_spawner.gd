class_name WreckSpawner
extends Node3D
## Gerenciador determinístico de destroços por seed com streaming por proximidade, catálogo categorizado e regras de diversidade.

signal wrecks_generated(count: int)
signal wreck_stream_changed(loaded_count: int, total_count: int)

const WRECK_DATA_SCRIPT := preload("res://map/wrecks/wreck_data.gd")
const WRECK_SITE_SCRIPT := preload("res://map/wrecks/wreck_site.gd")
const DEFAULT_CATALOG := preload("res://map/wrecks/catalog/default_wreck_catalog.tres")

@export var catalog: WreckCatalog = DEFAULT_CATALOG
@export var load_radius: float = 95.0
@export var unload_radius: float = 125.0
@export var stream_check_interval: float = 0.25
@export var min_dock_clearance: float = 42.0
@export var min_spawn_clearance: float = 34.0
@export var min_island_clearance: float = 14.0
@export var min_wreck_spacing: float = 36.0
@export var surface_site_count: int = 3
@export var shallow_site_count: int = 5
@export var deep_site_count: int = 4
@export var ambient_debris_count: int = 6

var _wrecks: Array[WreckData] = []
var _by_id: Dictionary = {}
var _site_nodes: Dictionary = {}
var _loaded_ids: Dictionary = {}

var _ocean: Ocean = null
var _dock: DockHub = null
var _islands: Array[Island] = []
var _landmarks: MapLandmarkRegistry = null
var _track_boat: Node3D = null
var _track_player: Node3D = null

var _last_seed: int = 47
var _last_operational_radius: float = 280.0
var _last_tether_max_len: float = 25.0
var _regen_counter: int = 0
var _stream_timer: float = 0.0


static func get_default_piece_count_for_kind(kind: WreckData.WreckKind, rng: RandomNumberGenerator) -> int:
	match kind:
		WreckData.WreckKind.AMBIENT_DEBRIS:
			return rng.randi_range(4, 7)
		WreckData.WreckKind.DRIFT_SURFACE:
			return rng.randi_range(6, 9)
		WreckData.WreckKind.SHALLOW_WRECK:
			return rng.randi_range(8, 11)
		WreckData.WreckKind.DEEP_WRECK:
			return rng.randi_range(9, 12)
		_:
			return rng.randi_range(6, 9)


## Sorteio determinístico em duas etapas (Categoria -> Modelo) respeitando:
## 1. Sem repetição de piece_id enquanto distinct_model_count < min_distinct_models_before_repeat (8).
## 2. Primeiro modelo de metal define first_metal_category e reduz o peso dessa categoria nos sorteios seguintes.
## 3. Metal NUNCA flutua; madeira sorteia flutuação conforme floating_wood_probability.
## 4. Suporte nativo para THIN/THICK em BARRAS_DE_METAL via bar_profile_weights.
static func roll_site_composition(
	p_catalog: WreckCatalog,
	site_seed: int,
	piece_count: int,
	wreck_kind: WreckData.WreckKind = WreckData.WreckKind.SHALLOW_WRECK
) -> Dictionary:
	var result: Dictionary = {
		"seed": site_seed,
		"pieces": [],
		"total_count": 0,
		"distinct_model_count": 0,
		"repeat_count": 0,
		"repeats_before_threshold": 0,
		"first_metal_category": -1,
		"floating_count": 0,
		"submerged_count": 0,
		"category_counts": {},
		"used_piece_ids": {},
	}
	if p_catalog == null or piece_count <= 0:
		return result

	var valid_pieces: Array[WreckPieceData] = p_catalog.get_valid_pieces()
	if valid_pieces.is_empty():
		return result

	# Agrupa modelos válidos por categoria uma única vez.
	var by_cat: Dictionary = {}
	for cat: int in WreckPieceData.get_all_categories():
		by_cat[cat] = []
	for p: WreckPieceData in valid_pieces:
		var c: int = int(p.category)
		(by_cat[c] as Array).append(p)

	var rng := RandomNumberGenerator.new()
	rng.seed = int((absi(site_seed) * 1664525 + 1013904223) & 0x7FFFFFFF)

	var min_distinct: int = maxi(p_catalog.min_distinct_models_before_repeat, 1)
	var same_metal_mult: float = clampf(p_catalog.first_metal_same_type_weight_multiplier, 0.0, 2.0)
	var float_prob: float = clampf(p_catalog.floating_wood_probability, 0.0, 1.0)

	var used_ids: Dictionary = {}
	var distinct_count: int = 0
	var repeat_count: int = 0
	var repeats_before_threshold: int = 0
	var first_metal_cat: int = -1
	var cat_counts: Dictionary = {}
	var specs: Array[Dictionary] = []

	for _i: int in range(piece_count):
		var disallow_repeats: bool = distinct_count < min_distinct
		var picked: WreckPieceData = _pick_piece_two_stage(
			rng,
			p_catalog,
			by_cat,
			used_ids,
			disallow_repeats,
			first_metal_cat,
			same_metal_mult
		)
		# Fallback seguro caso todos os modelos do catálogo tenham se esgotado antes do limiar.
		if picked == null and disallow_repeats:
			picked = _pick_piece_two_stage(
				rng,
				p_catalog,
				by_cat,
				used_ids,
				false,
				first_metal_cat,
				same_metal_mult
			)
		if picked == null:
			break

		var pid: StringName = picked.piece_id
		if used_ids.has(pid):
			repeat_count += 1
			if distinct_count < min_distinct:
				repeats_before_threshold += 1
			used_ids[pid] = int(used_ids[pid]) + 1
		else:
			used_ids[pid] = 1
			distinct_count += 1

		var p_cat: int = int(picked.category)
		cat_counts[p_cat] = int(cat_counts.get(p_cat, 0)) + 1

		var is_metal_eff: bool = picked.get_effective_is_metal()
		if is_metal_eff and first_metal_cat == -1:
			first_metal_cat = p_cat

		var is_floating: bool = false
		if not is_metal_eff and picked.get_effective_can_float():
			is_floating = rng.randf() < float_prob

		var sc_lo: float = minf(picked.random_scale_range.x, picked.random_scale_range.y)
		var sc_hi: float = maxf(picked.random_scale_range.x, picked.random_scale_range.y)
		var piece_scale: float = rng.randf_range(sc_lo, sc_hi)

		specs.append({
			"data": picked,
			"piece_id": pid,
			"category": p_cat,
			"is_metal": is_metal_eff,
			"is_floating": is_floating,
			"scale": piece_scale,
			"yaw": rng.randf_range(0.0, TAU),
			"wave_phase": rng.randf_range(0.0, TAU),
			"tilt_jitter": Vector2(rng.randf_range(-0.14, 0.14), rng.randf_range(-0.14, 0.14)),
			"radial_rest_pitch": rng.randf_range(1.22, 1.50),
			"radial_rest_side": -1.0 if rng.randf() < 0.5 else 1.0,
			"tether_radius": WreckPieceInstance.DEFAULT_TETHER_RADIUS,
			"local_offset_xz": Vector2.ZERO,
		})

	# Em locais DRIFT_SURFACE, se houver madeira e nenhuma saiu flutuante, promove 1 madeira (nunca metal).
	if wreck_kind == WreckData.WreckKind.DRIFT_SURFACE:
		var has_float: bool = false
		var first_wood_idx: int = -1
		for idx: int in range(specs.size()):
			var sp: Dictionary = specs[idx]
			if bool(sp["is_floating"]):
				has_float = true
				break
			var pd: WreckPieceData = sp["data"] as WreckPieceData
			if first_wood_idx == -1 and pd != null and pd.get_effective_can_float():
				first_wood_idx = idx
		if not has_float and first_wood_idx != -1:
			specs[first_wood_idx]["is_floating"] = true

	# Espalhamento determinístico por camada (superfície vs leito) evitando sobreposição imediata.
	var placed_float: Array[Vector2] = []
	var placed_sub: Array[Vector2] = []
	var floating_count: int = 0
	var submerged_count: int = 0
	for idx: int in range(specs.size()):
		var is_fl: bool = bool(specs[idx]["is_floating"])
		var layer_placed: Array[Vector2] = placed_float if is_fl else placed_sub
		var spread_max: float = clampf(2.1 + float(specs.size()) * 0.30, 2.8, 6.2)
		var off := Vector2.ZERO
		for _attempt: int in range(36):
			var ang: float = rng.randf_range(0.0, TAU)
			var rad: float = sqrt(rng.randf()) * spread_max
			var cand := Vector2(cos(ang) * rad, sin(ang) * rad)
			var ok: bool = true
			for other: Vector2 in layer_placed:
				if cand.distance_to(other) < 1.15:
					ok = false
					break
			off = cand
			if ok:
				break
		layer_placed.append(off)
		specs[idx]["local_offset_xz"] = off
		if is_fl:
			floating_count += 1
		else:
			submerged_count += 1

	result["pieces"] = specs
	result["total_count"] = specs.size()
	result["distinct_model_count"] = distinct_count
	result["repeat_count"] = repeat_count
	result["repeats_before_threshold"] = repeats_before_threshold
	result["first_metal_category"] = first_metal_cat
	result["floating_count"] = floating_count
	result["submerged_count"] = submerged_count
	result["category_counts"] = cat_counts
	result["used_piece_ids"] = used_ids
	return result


static func _pick_piece_two_stage(
	rng: RandomNumberGenerator,
	p_catalog: WreckCatalog,
	by_cat: Dictionary,
	used_ids: Dictionary,
	disallow_repeats: bool,
	first_metal_cat: int,
	same_metal_mult: float
) -> WreckPieceData:
	# Etapa A: montar lista de categorias elegíveis e seus pesos efetivos.
	var eligible_cats: Array[int] = []
	var eligible_weights: Array[float] = []
	var cat_candidates: Dictionary = {}
	var total_cat_w: float = 0.0

	for cat: int in WreckPieceData.get_all_categories():
		var raw_list: Array = by_cat.get(cat, []) as Array
		if raw_list.is_empty():
			continue
		var cands: Array[WreckPieceData] = []
		for p_var: Variant in raw_list:
			var p: WreckPieceData = p_var as WreckPieceData
			if p == null:
				continue
			if disallow_repeats and used_ids.has(p.piece_id):
				continue
			cands.append(p)
		if cands.is_empty():
			continue

		var w: float = p_catalog.get_category_weight(cat)
		if cat == first_metal_cat and first_metal_cat != -1:
			w *= same_metal_mult
		if w <= 0.0:
			continue

		eligible_cats.append(cat)
		eligible_weights.append(w)
		cat_candidates[cat] = cands
		total_cat_w += w

	if eligible_cats.is_empty() or total_cat_w <= 0.0:
		return null

	var roll_c: float = rng.randf() * total_cat_w
	var chosen_cat: int = eligible_cats[eligible_cats.size() - 1]
	var acc_c: float = 0.0
	for i: int in range(eligible_cats.size()):
		acc_c += eligible_weights[i]
		if roll_c <= acc_c:
			chosen_cat = eligible_cats[i]
			break

	# Etapa B: sortear modelo dentro da categoria escolhida (com suporte a THIN/THICK em BARRAS_DE_METAL).
	var pool: Array[WreckPieceData] = cat_candidates[chosen_cat] as Array[WreckPieceData]
	var piece_weights: Array[float] = []
	var total_pw: float = 0.0
	for p: WreckPieceData in pool:
		var pw: float = maxf(p.base_weight, 0.0)
		if p.category == WreckPieceData.WreckCategory.BARRAS_DE_METAL and p.bar_profile != WreckPieceData.MetalBarProfile.NONE:
			pw *= p_catalog.get_bar_profile_weight(int(p.bar_profile))
		if not disallow_repeats and used_ids.has(p.piece_id):
			pw *= 0.35
		piece_weights.append(pw)
		total_pw += pw

	if total_pw <= 0.0:
		return pool[rng.randi_range(0, pool.size() - 1)]

	var roll_p: float = rng.randf() * total_pw
	var acc_p: float = 0.0
	for i: int in range(pool.size()):
		acc_p += piece_weights[i]
		if roll_p <= acc_p:
			return pool[i]
	return pool[pool.size() - 1]


func _resolve_catalog() -> WreckCatalog:
	if catalog == null:
		catalog = DEFAULT_CATALOG
	return catalog


func get_catalog() -> WreckCatalog:
	return _resolve_catalog()


func bind_tracking_targets(target_boat: Node3D, target_player: Node3D) -> void:
	_track_boat = target_boat
	_track_player = target_player
	force_update_streaming()


func _process(delta: float) -> void:
	if _wrecks.is_empty():
		return
	_stream_timer += delta
	if _stream_timer >= maxf(stream_check_interval, 0.05):
		_stream_timer = 0.0
		force_update_streaming()


func generate_wrecks(
	seed_value: int,
	ocean: Ocean,
	dock_hub: DockHub,
	islands: Array[Island],
	landmarks: MapLandmarkRegistry,
	operational_radius: float,
	tether_max_length: float = 25.0
) -> Array[WreckData]:
	_clear_all()
	_last_seed = seed_value
	_ocean = ocean
	_dock = dock_hub
	_islands = islands.duplicate()
	_landmarks = landmarks
	_last_operational_radius = operational_radius
	_last_tether_max_len = maxf(tether_max_length, 15.0)

	if _ocean == null:
		wrecks_generated.emit(0)
		return []

	var combined_seed: int = int((absi(seed_value + _regen_counter * 9973) * 1103515245 + 77777) & 0x7FFFFFFF)
	var rng := RandomNumberGenerator.new()
	rng.seed = combined_seed

	var dock_xz := Vector2(-14.0, -14.0)
	if _dock != null and is_instance_valid(_dock):
		var d_pos: Vector3 = _dock.global_position if _dock.is_inside_tree() else _dock.position
		dock_xz = Vector2(d_pos.x, d_pos.z)

	var max_r: float = maxf(operational_radius - 26.0, 90.0)
	var placed_xz: Array[Vector2] = []

	_populate_kind(rng, WreckData.WreckKind.DRIFT_SURFACE, surface_site_count, "surf", dock_xz, max_r, placed_xz, 4.5, 46.0, false, SeabedBiomes.PrimaryBiome.SHALLOW, 52.0, 155.0)
	_populate_kind(rng, WreckData.WreckKind.SHALLOW_WRECK, shallow_site_count, "shal", dock_xz, max_r, placed_xz, 4.2, 14.5, true, SeabedBiomes.PrimaryBiome.SHALLOW, min_dock_clearance, max_r)

	var max_deep: float = minf(maxf(_last_tether_max_len - 3.5, 18.0), 42.0)
	var deep_created: int = _populate_kind(rng, WreckData.WreckKind.DEEP_WRECK, deep_site_count, "deep", dock_xz, max_r, placed_xz, 15.0, max_deep, true, SeabedBiomes.PrimaryBiome.OCEANIC, min_dock_clearance + 12.0, max_r)
	if deep_created < deep_site_count:
		var relaxed_max: float = minf(maxf(_last_tether_max_len - 2.5, 19.5), 42.0)
		_populate_kind(rng, WreckData.WreckKind.DEEP_WRECK, deep_site_count - deep_created, "deep_r", dock_xz, max_r, placed_xz, 12.5, relaxed_max, false, SeabedBiomes.PrimaryBiome.OCEANIC, min_dock_clearance + 10.0, max_r)

	_populate_kind(rng, WreckData.WreckKind.AMBIENT_DEBRIS, ambient_debris_count, "amb", dock_xz, max_r, placed_xz, 3.5, 36.0, false, SeabedBiomes.PrimaryBiome.SHALLOW, min_dock_clearance, max_r)

	wrecks_generated.emit(_wrecks.size())
	force_update_streaming()
	return _wrecks.duplicate()


func regenerate_wrecks(bump_seed: bool = true) -> Array[WreckData]:
	if bump_seed:
		_regen_counter += 1
	return generate_wrecks(
		_last_seed,
		_ocean,
		_dock,
		_islands,
		_landmarks,
		_last_operational_radius,
		_last_tether_max_len
	)


func sync_heights_to_seabed() -> void:
	if _ocean == null or not is_instance_valid(_ocean):
		return
	for w: WreckData in _wrecks:
		if w == null:
			continue
		var sb_y: float = _ocean.get_seabed_height(w.position)
		w.seabed_depth = maxf(-sb_y, 0.0)
		if w.wreck_kind == WreckData.WreckKind.DRIFT_SURFACE:
			w.position.y = _ocean.get_wave_height(w.position)
			w.depth = 0.0
		elif w.wreck_kind == WreckData.WreckKind.AMBIENT_DEBRIS and w.depth <= 0.1:
			w.position.y = _ocean.get_wave_height(w.position)
			w.depth = 0.0
		else:
			w.position.y = sb_y
			w.depth = w.seabed_depth
	for site_var: Variant in _site_nodes.values():
		var site: WreckSite = site_var as WreckSite
		if site != null and is_instance_valid(site):
			site.sync_height_to_seabed(_ocean)


func force_update_streaming() -> void:
	if _wrecks.is_empty():
		return
	var focus_points: Array[Vector2] = _gather_focus_points_xz()
	var effective_unload: float = maxf(unload_radius, load_radius + 8.0)
	var changed: bool = false

	for w: WreckData in _wrecks:
		if w == null:
			continue
		var w_xz := Vector2(w.position.x, w.position.z)
		var min_dist: float = INF
		for fp: Vector2 in focus_points:
			var d: float = w_xz.distance_to(fp)
			if d < min_dist:
				min_dist = d

		var is_loaded: bool = _loaded_ids.has(w.wreck_id)
		if not is_loaded and min_dist <= load_radius:
			var site: WreckSite = _ensure_site_node(w)
			site.set_streamed_active(true)
			_loaded_ids[w.wreck_id] = true
			changed = true
		elif is_loaded and min_dist > effective_unload:
			var site: WreckSite = _site_nodes.get(w.wreck_id, null) as WreckSite
			if site != null and is_instance_valid(site):
				site.set_streamed_active(false)
			_loaded_ids.erase(w.wreck_id)
			changed = true

	if changed:
		wreck_stream_changed.emit(_loaded_ids.size(), _wrecks.size())


func select_wreck_for_mission(
	mission: MissionData,
	seed_value: int,
	tether_max_length: float = 25.0,
	exclude_ids: Array[StringName] = []
) -> Dictionary:
	if mission == null or _wrecks.is_empty():
		return {"wreck": null, "used_fallback": true, "reason": "no_wrecks_available"}

	var desired_max: float = mission.max_depth_hint if mission.max_depth_hint > 0.0 else 44.0
	var reach_cap: float = maxf(tether_max_length - 2.0, 18.0)
	var eff_max_depth: float = minf(desired_max, reach_cap)
	var eff_min_depth: float = maxf(mission.required_min_depth, 0.0)
	var desired_biome: StringName = mission.biome

	var strict_pool: Array[WreckData] = []
	var relax_biome_pool: Array[WreckData] = []
	var non_abyss_reach_pool: Array[WreckData] = []
	var any_non_abyss_pool: Array[WreckData] = []

	for w: WreckData in _wrecks:
		if w == null or exclude_ids.has(w.wreck_id):
			continue
		if w.biome == SeabedBiomes.PrimaryBiome.ABYSSAL:
			continue
		any_non_abyss_pool.append(w)

		if mission.is_surface_only:
			if w.wreck_kind == WreckData.WreckKind.DRIFT_SURFACE:
				strict_pool.append(w)
				relax_biome_pool.append(w)
			elif w.depth <= 12.0:
				non_abyss_reach_pool.append(w)
			continue

		if w.wreck_kind == WreckData.WreckKind.DRIFT_SURFACE:
			continue
		if w.depth <= maxf(tether_max_length - 1.5, 18.0):
			non_abyss_reach_pool.append(w)

		var depth_ok: bool = w.depth >= eff_min_depth and w.depth <= eff_max_depth
		if depth_ok:
			relax_biome_pool.append(w)
			var biome_id: StringName = SeabedBiomes.get_biome_id(w.biome)
			if desired_biome.is_empty() or biome_id == desired_biome:
				strict_pool.append(w)

	var pool: Array[WreckData] = strict_pool
	var used_fallback: bool = false
	var reason: String = ""
	if pool.is_empty() and not relax_biome_pool.is_empty():
		pool = relax_biome_pool
		used_fallback = true
		reason = "relaxed_biome_filter"
	elif pool.is_empty() and not non_abyss_reach_pool.is_empty():
		pool = non_abyss_reach_pool
		used_fallback = true
		reason = "relaxed_depth_within_tether"
	elif pool.is_empty() and not any_non_abyss_pool.is_empty():
		pool = any_non_abyss_pool
		used_fallback = true
		reason = "any_non_abyssal_wreck"
	elif pool.is_empty():
		pool = _wrecks
		used_fallback = true
		reason = "any_existing_wreck"

	var pick_hash: int = int((absi(seed_value) * 2654435761 + absi(String(mission.mission_id).hash())) & 0x7FFFFFFF)
	var chosen: WreckData = pool[pick_hash % pool.size()]
	return {
		"wreck": chosen,
		"used_fallback": used_fallback,
		"reason": reason,
	}


func get_all_wrecks() -> Array[WreckData]:
	return _wrecks.duplicate()


func get_wreck_by_id(p_id: StringName) -> WreckData:
	return _by_id.get(p_id, null) as WreckData


func get_total_wreck_count() -> int:
	return _wrecks.size()


func get_loaded_wreck_count() -> int:
	return _loaded_ids.size()


func is_wreck_loaded(p_id: StringName) -> bool:
	return _loaded_ids.has(p_id)


func get_wreck_site_node(p_id: StringName) -> WreckSite:
	return _site_nodes.get(p_id, null) as WreckSite


func get_nearest_wreck_data(world_pos: Vector3) -> WreckData:
	var best: WreckData = null
	var best_d2: float = INF
	var ref_xz := Vector2(world_pos.x, world_pos.z)
	for w: WreckData in _wrecks:
		if w == null:
			continue
		var d2: float = ref_xz.distance_squared_to(Vector2(w.position.x, w.position.z))
		if d2 < best_d2:
			best_d2 = d2
			best = w
	return best


func get_nearest_wreck_site(world_pos: Vector3, ensure_loaded: bool = false) -> WreckSite:
	var nearest: WreckData = get_nearest_wreck_data(world_pos)
	if nearest == null:
		return null
	var site: WreckSite = _site_nodes.get(nearest.wreck_id, null) as WreckSite
	if site == null and ensure_loaded:
		site = _ensure_site_node(nearest)
		site.set_streamed_active(true)
		_loaded_ids[nearest.wreck_id] = true
		wreck_stream_changed.emit(_loaded_ids.size(), _wrecks.size())
	return site


func reroll_wreck_site(wreck_id: StringName, bump_seed: bool = true, forced_count: int = -1) -> WreckSite:
	var w: WreckData = get_wreck_by_id(wreck_id)
	if w == null:
		return null
	if bump_seed:
		w.props_seed = int((absi(w.props_seed) + 7919) & 0x7FFFFFFF)
		if w.props_seed <= 0:
			w.props_seed = 47
	if forced_count >= 0:
		w.forced_piece_count = forced_count
	var was_active: bool = _loaded_ids.has(wreck_id)
	var site: WreckSite = _ensure_site_node(w)
	site.configure(w, _ocean, _resolve_catalog())
	site.set_streamed_active(was_active)
	return site


func _populate_kind(
	rng: RandomNumberGenerator,
	kind: WreckData.WreckKind,
	count: int,
	prefix: String,
	dock_xz: Vector2,
	max_r: float,
	placed_xz: Array[Vector2],
	min_depth: float,
	max_depth: float,
	require_exact_biome: bool,
	target_biome: SeabedBiomes.PrimaryBiome,
	min_dist_from_dock: float,
	max_dist_from_dock: float
) -> int:
	var created: int = 0
	for idx: int in range(count):
		var found: bool = false
		var chosen_xz := Vector2.ZERO
		var chosen_sb_y: float = -8.0
		var chosen_depth: float = 8.0
		var chosen_biome: SeabedBiomes.PrimaryBiome = target_biome

		for _attempt: int in range(140):
			var ang: float = rng.randf_range(0.0, TAU)
			var rad: float = rng.randf_range(min_spawn_clearance, max_r)
			var cand := Vector2(cos(ang) * rad, sin(ang) * rad)
			if cand.length() > max_r:
				continue
			var d_dock: float = cand.distance_to(dock_xz)
			if d_dock < min_dist_from_dock or d_dock > max_dist_from_dock:
				continue
			if cand.length() < min_spawn_clearance:
				continue
			if _is_near_island(cand):
				continue
			if _is_near_existing(cand, placed_xz):
				continue

			var info: Dictionary = _ocean.get_seabed_info_at(cand.x, cand.y)
			var biome_val: SeabedBiomes.PrimaryBiome = int(info.get("biome", SeabedBiomes.PrimaryBiome.SHALLOW)) as SeabedBiomes.PrimaryBiome
			if biome_val == SeabedBiomes.PrimaryBiome.LAND or biome_val == SeabedBiomes.PrimaryBiome.ABYSSAL:
				continue
			var sb_depth: float = float(info.get("depth", 0.0))
			if sb_depth >= 48.0:
				continue
			if sb_depth < min_depth or sb_depth > max_depth:
				continue
			if require_exact_biome and biome_val != target_biome:
				continue

			chosen_xz = cand
			chosen_sb_y = float(info.get("height", -sb_depth))
			chosen_depth = sb_depth
			chosen_biome = biome_val
			found = true
			break

		if not found:
			continue

		placed_xz.append(chosen_xz)
		var is_surface_item: bool = (
			kind == WreckData.WreckKind.DRIFT_SURFACE
			or (kind == WreckData.WreckKind.AMBIENT_DEBRIS and rng.randf() < 0.35)
		)
		var w: WreckData = WRECK_DATA_SCRIPT.new() as WreckData
		w.wreck_id = StringName("%s_%02d" % [prefix, idx + 1])
		w.wreck_kind = kind
		w.biome = chosen_biome
		w.seabed_depth = chosen_depth
		if is_surface_item:
			w.position = Vector3(chosen_xz.x, _ocean.global_position.y, chosen_xz.y)
			w.depth = 0.0
		else:
			w.position = Vector3(chosen_xz.x, chosen_sb_y, chosen_xz.y)
			w.depth = chosen_depth
		w.props_seed = rng.randi_range(1, 2147483000)
		if _landmarks != null and is_instance_valid(_landmarks):
			var lm: LandmarkMarker = _landmarks.find_reference_landmark(w.position)
			if lm != null:
				w.landmark_ref_id = lm.landmark_id
		_wrecks.append(w)
		_by_id[w.wreck_id] = w
		created += 1

	return created


func _is_near_island(cand_xz: Vector2) -> bool:
	for isl: Island in _islands:
		if isl == null or not is_instance_valid(isl):
			continue
		var isl_pos: Vector3 = isl.global_position if isl.is_inside_tree() else isl.position
		if cand_xz.distance_to(Vector2(isl_pos.x, isl_pos.z)) < isl.coast_radius + min_island_clearance:
			return true
	return false


func _is_near_existing(cand_xz: Vector2, placed: Array[Vector2]) -> bool:
	for other: Vector2 in placed:
		if cand_xz.distance_to(other) < min_wreck_spacing:
			return true
	return false


func _gather_focus_points_xz() -> Array[Vector2]:
	var pts: Array[Vector2] = []
	if _track_boat != null and is_instance_valid(_track_boat):
		var bp: Vector3 = _track_boat.global_position if _track_boat.is_inside_tree() else _track_boat.position
		pts.append(Vector2(bp.x, bp.z))
	if _track_player != null and is_instance_valid(_track_player):
		var pp: Vector3 = _track_player.global_position if _track_player.is_inside_tree() else _track_player.position
		pts.append(Vector2(pp.x, pp.z))
	if pts.is_empty():
		pts.append(Vector2.ZERO)
	return pts


func _ensure_site_node(w: WreckData) -> WreckSite:
	var existing: WreckSite = _site_nodes.get(w.wreck_id, null) as WreckSite
	if existing != null and is_instance_valid(existing):
		return existing
	var site: WreckSite = WRECK_SITE_SCRIPT.new() as WreckSite
	add_child(site)
	site.configure(w, _ocean, _resolve_catalog())
	_site_nodes[w.wreck_id] = site
	return site


func _clear_all() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_wrecks.clear()
	_by_id.clear()
	_site_nodes.clear()
	_loaded_ids.clear()
