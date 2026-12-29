class_name MapLandmarkRegistry
extends Node3D
## Registro determinístico de marcos geográficos e gerador de descrições espaciais vagas (sem coordenadas/metros).

signal landmarks_rebuilt(count: int)

const LANDMARK_MARKER_SCRIPT := preload("res://map/landmarks/landmark_marker.gd")

const DIRECTION_KEYS: Array[String] = [
	"landmarks.directions.n",
	"landmarks.directions.ne",
	"landmarks.directions.e",
	"landmarks.directions.se",
	"landmarks.directions.s",
	"landmarks.directions.sw",
	"landmarks.directions.w",
	"landmarks.directions.nw",
]

const ROCK_NAME_KEYS: Array[String] = [
	"landmarks.names.rock_0",
	"landmarks.names.rock_1",
	"landmarks.names.rock_2",
	"landmarks.names.rock_3",
	"landmarks.names.rock_4",
]

const ROCK_NAME_FALLBACKS: Array[String] = [
	"Rochedo da Aguja",
	"Ilhota Cinza",
	"Pedra do Canal",
	"Costão Norte",
	"Escarpas Baixas",
]

var _landmarks: Array[LandmarkMarker] = []
var _by_id: Dictionary = {}
var _ocean: Ocean = null


func rebuild_from_map(
	seed_value: int,
	ocean: Ocean,
	dock_hub: DockHub,
	islands: Array[Island],
	operational_radius: float
) -> void:
	_clear_landmarks()
	_ocean = ocean

	var rng := RandomNumberGenerator.new()
	rng.seed = int((absi(seed_value) * 1103515245 + 12345) & 0x7FFFFFFF)

	var dock_pos := Vector3(-14.0, 0.0, -14.0)
	if dock_hub != null and is_instance_valid(dock_hub):
		dock_pos = dock_hub.global_position if dock_hub.is_inside_tree() else dock_hub.position
		_add_landmark(
			&"dock_hub",
			LandmarkMarker.LandmarkKind.DOCK,
			"landmarks.names.dock",
			"Cais",
			dock_pos,
			12.0,
			1.20,
			seed_value + 7,
			ocean,
			-1
		)

	var sorted_islands: Array[Island] = []
	for isl: Island in islands:
		if isl != null and is_instance_valid(isl):
			sorted_islands.append(isl)
	sorted_islands.sort_custom(func(a: Island, b: Island) -> bool: return a.island_id < b.island_id)

	# Escolhe 1 ilha adequada para o farol (maior pico com costa >= 15 m).
	var lighthouse_island: Island = null
	var best_peak: float = -1.0
	for isl: Island in sorted_islands:
		if isl.coast_radius >= 15.0 and isl.peak_height > best_peak:
			best_peak = isl.peak_height
			lighthouse_island = isl
	if lighthouse_island == null and not sorted_islands.is_empty():
		lighthouse_island = sorted_islands[0]

	var rock_idx: int = 0
	for isl: Island in sorted_islands:
		var base_y: float = maxf(isl.peak_height * 0.65, 2.0)
		if ocean != null:
			base_y = maxf(ocean.get_seabed_height(isl.position) - 0.35, 1.5)
		var lm_pos := Vector3(isl.position.x, base_y, isl.position.z)
		if isl == lighthouse_island:
			_add_landmark(
				&"lighthouse_main",
				LandmarkMarker.LandmarkKind.LIGHTHOUSE,
				"landmarks.names.lighthouse",
				"Farol Velho",
				lm_pos,
				isl.coast_radius,
				1.30,
				seed_value + isl.island_id * 31 + 19,
				ocean,
				isl.island_id
			)
		else:
			var name_idx: int = rock_idx % ROCK_NAME_KEYS.size()
			_add_landmark(
				StringName("high_rock_%02d" % isl.island_id),
				LandmarkMarker.LandmarkKind.HIGH_ROCK,
				ROCK_NAME_KEYS[name_idx],
				ROCK_NAME_FALLBACKS[name_idx],
				lm_pos,
				isl.coast_radius,
				1.05,
				seed_value + isl.island_id * 43 + 53,
				ocean,
				isl.island_id
			)
			rock_idx += 1

	_spawn_sector_buoys(rng, seed_value, ocean, dock_pos, sorted_islands, operational_radius)
	landmarks_rebuilt.emit(_landmarks.size())


func _spawn_sector_buoys(
	rng: RandomNumberGenerator,
	seed_value: int,
	ocean: Ocean,
	dock_pos: Vector3,
	islands: Array[Island],
	operational_radius: float
) -> void:
	if ocean == null:
		return
	var buoy_ids: Array[StringName] = [&"sector_buoy_01", &"sector_buoy_02"]
	var buoy_keys: Array[String] = ["landmarks.names.buoy_alpha", "landmarks.names.buoy_bravo"]
	var buoy_fallbacks: Array[String] = ["Boia de Setor Alfa", "Boia de Setor Bravo"]
	var placed: Array[Vector2] = []
	var max_r: float = maxf(operational_radius * 0.78, 80.0)

	for b_idx: int in range(buoy_ids.size()):
		var found: bool = false
		var chosen_xz := Vector2.ZERO
		for pass_idx: int in range(2):
			var min_d: float = 10.0 if pass_idx == 0 else 6.0
			var max_d: float = 23.0 if pass_idx == 0 else 32.0
			for _attempt: int in range(96):
				var ang: float = rng.randf_range(0.0, TAU)
				var rad: float = rng.randf_range(58.0, max_r)
				var cand := Vector2(cos(ang) * rad, sin(ang) * rad)
				if cand.distance_to(Vector2(dock_pos.x, dock_pos.z)) < 55.0:
					continue
				if cand.length() < 48.0:
					continue
				var near_island: bool = false
				for isl: Island in islands:
					var isl_xz := Vector2(isl.position.x, isl.position.z)
					if cand.distance_to(isl_xz) < isl.coast_radius + 18.0:
						near_island = true
						break
				if near_island:
					continue
				var near_other: bool = false
				for other_xz: Vector2 in placed:
					if cand.distance_to(other_xz) < 75.0:
						near_other = true
						break
				if near_other:
					continue
				var d_val: float = ocean.get_depth_at(cand.x, cand.y)
				if d_val >= min_d and d_val <= max_d:
					chosen_xz = cand
					found = true
					break
			if found:
				break
		if found:
			placed.append(chosen_xz)
			var w_y: float = ocean.get_wave_height(Vector3(chosen_xz.x, 0.0, chosen_xz.y))
			_add_landmark(
				buoy_ids[b_idx],
				LandmarkMarker.LandmarkKind.SECTOR_BUOY,
				buoy_keys[b_idx],
				buoy_fallbacks[b_idx],
				Vector3(chosen_xz.x, w_y, chosen_xz.y),
				6.0,
				0.85,
				seed_value + 701 + b_idx * 97,
				ocean,
				-1
			)


func _add_landmark(
	p_id: StringName,
	p_kind: LandmarkMarker.LandmarkKind,
	p_name_key: String,
	p_fallback: String,
	p_pos: Vector3,
	p_footprint: float,
	p_priority: float,
	p_seed: int,
	target_ocean: Ocean,
	p_island_id: int
) -> LandmarkMarker:
	var marker: LandmarkMarker = LANDMARK_MARKER_SCRIPT.new() as LandmarkMarker
	add_child(marker)
	marker.configure(
		p_id,
		p_kind,
		p_name_key,
		p_fallback,
		p_pos,
		p_footprint,
		p_priority,
		p_seed,
		target_ocean,
		p_island_id
	)
	_landmarks.append(marker)
	_by_id[p_id] = marker
	return marker


func _clear_landmarks() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_landmarks.clear()
	_by_id.clear()


func sync_heights_to_seabed(ocean: Ocean) -> void:
	_ocean = ocean
	for lm: LandmarkMarker in _landmarks:
		if is_instance_valid(lm):
			lm.sync_height_to_seabed(ocean)


func get_landmarks() -> Array[LandmarkMarker]:
	return _landmarks.duplicate()


func get_landmark_by_id(p_id: StringName) -> LandmarkMarker:
	return _by_id.get(p_id, null) as LandmarkMarker


func get_landmark_count() -> int:
	return _landmarks.size()


func get_radar_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for lm: LandmarkMarker in _landmarks:
		if not is_instance_valid(lm):
			continue
		var pos: Vector3 = lm.global_position if lm.is_inside_tree() else lm.position
		entries.append({
			"id": lm.landmark_id,
			"kind": int(lm.kind),
			"pos_xz": Vector2(pos.x, pos.z),
			"radius": lm.get_radar_radius(),
		})
	return entries


func find_reference_landmark(world_pos: Vector3) -> LandmarkMarker:
	var best: LandmarkMarker = null
	var best_score: float = INF
	var target_xz := Vector2(world_pos.x, world_pos.z)
	for lm: LandmarkMarker in _landmarks:
		if not is_instance_valid(lm):
			continue
		var lm_pos: Vector3 = lm.global_position if lm.is_inside_tree() else lm.position
		var dist: float = target_xz.distance_to(Vector2(lm_pos.x, lm_pos.z))
		var score: float = dist / maxf(lm.priority_weight, 0.25)
		if score < best_score:
			best_score = score
			best = lm
	return best


func build_area_hint(world_pos: Vector3, biome_id: int = -1) -> String:
	var ref: LandmarkMarker = find_reference_landmark(world_pos)
	var biome_text: String = ""
	if biome_id >= 0 and biome_id != int(SeabedBiomes.PrimaryBiome.LAND):
		biome_text = SeabedBiomes.get_biome_display_name(biome_id as SeabedBiomes.PrimaryBiome)
	elif _ocean != null and is_instance_valid(_ocean):
		var sampled_biome: SeabedBiomes.PrimaryBiome = _ocean.get_biome_at(world_pos.x, world_pos.z)
		if sampled_biome == SeabedBiomes.PrimaryBiome.LAND:
			biome_text = LocalizationManager.t("biomes.shallow")
		else:
			biome_text = SeabedBiomes.get_biome_display_name(sampled_biome)
	else:
		biome_text = LocalizationManager.t("biomes.shallow")

	if ref == null:
		return LocalizationManager.t("landmarks.hint_fallback", {"biome": biome_text}, biome_text)

	var ref_pos: Vector3 = ref.global_position if ref.is_inside_tree() else ref.position
	var dx: float = world_pos.x - ref_pos.x
	var dz: float = world_pos.z - ref_pos.z
	var raw_dist: float = Vector2(dx, dz).length()
	var edge_dist: float = maxf(raw_dist - ref.footprint_radius, 0.0)

	# Convenção Godot: -Z = Norte, +X = Leste, +Z = Sul, -X = Oeste.
	var deg: float = fposmod(rad_to_deg(atan2(dx, -dz)) + 22.5, 360.0)
	var dir_idx: int = int(floor(deg / 45.0)) % 8
	var dir_text: String = LocalizationManager.t(DIRECTION_KEYS[dir_idx])

	var dist_key: String = "landmarks.distance.near"
	if edge_dist > 125.0:
		dist_key = "landmarks.distance.far"
	elif edge_dist > 55.0:
		dist_key = "landmarks.distance.medium"
	var dist_text: String = LocalizationManager.t(dist_key)

	return LocalizationManager.t("landmarks.hint_template", {
		"biome": biome_text,
		"direction": dir_text,
		"distance": dist_text,
		"landmark": ref.get_display_name(),
	})
