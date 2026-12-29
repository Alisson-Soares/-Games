class_name ObjectivesManager
extends Node
## Fluxo da missão atual, critérios de conclusão, falha e consulta segura de progresso.

signal target_registered(target: RescueTarget)
signal target_rescued(target: RescueTarget, rescued_count: int, total_targets: int)
signal all_targets_rescued()
signal mission_accepted(mission: MissionData)
signal mission_completed(mission: MissionData, tier: StringName, payout: int)
signal mission_board_updated()
signal search_area_updated(center: Vector3, radius: float, hint: String)
signal mission_cleared()

const RESCUE_TARGET_SCRIPT := preload("res://objectives/rescue_target.gd")
const FINALE_CONTROLLER_SCRIPT := preload("res://objectives/finale_controller.gd")

const DEFAULT_MISSION_PATHS: Array[String] = [
	"res://objectives/missions/mission_01_pescador.tres",
	"res://objectives/missions/mission_02_caixa_preta.tres",
	"res://objectives/missions/mission_03_mar_aberto.tres",
	"res://objectives/missions/mission_seasonal_lua_sangue.tres",
]

@export var mission_active: bool = false
@export_range(0.0, 1.0, 0.01) var mission_progress_ratio: float = 0.0
@export var available_missions: Array[MissionData] = []
@export var show_seasonal_debug: bool = false

var rescued_count: int = 0
var completed_mission_ids: Array[StringName] = []
var active_mission: MissionData = null
var active_wreck: WreckData = null
var active_search_center: Vector3 = Vector3.ZERO
var active_search_radius: float = 0.0
var active_area_hint: String = ""
var active_target_position: Vector3 = Vector3.ZERO

var _targets: Array[RescueTarget] = []
var _rescued_lookup: Dictionary = {}
var _boat: Boat = null
var _ocean: Ocean = null
var _player: Player = null
var _economy: EconomyManager = null
var _map: MapController = null
var _psicose: PsicoseManager = null
var _weather: WeatherSystem = null
var _finale_controller: FinaleController = null
var _active_mission_target: RescueTarget = null
var _debug_gizmo_enabled: bool = false
var _debug_gizmo_node: Node3D = null
var _preview_hint_cache: Dictionary = {}
var debug_seasonal_tag_override: String = ""


func _ready() -> void:
	_ensure_default_missions()
	_ensure_finale_controller()


func _ensure_finale_controller() -> FinaleController:
	if _finale_controller == null or not is_instance_valid(_finale_controller):
		_finale_controller = get_node_or_null(NodePath("FinaleController")) as FinaleController
		if _finale_controller == null:
			_finale_controller = FINALE_CONTROLLER_SCRIPT.new() as FinaleController
			_finale_controller.name = "FinaleController"
			add_child(_finale_controller)
	return _finale_controller


func get_finale_controller() -> FinaleController:
	return _ensure_finale_controller()


func _ensure_default_missions() -> void:
	if not available_missions.is_empty():
		return
	for path: String in DEFAULT_MISSION_PATHS:
		if ResourceLoader.exists(path):
			var res: MissionData = ResourceLoader.load(path) as MissionData
			if res != null:
				available_missions.append(res)


func bind_economy(target_economy: EconomyManager) -> void:
	_economy = target_economy


func bind_world_references(
	target_map: MapController,
	target_psicose: PsicoseManager = null,
	target_weather: WeatherSystem = null
) -> void:
	_disconnect_weather_signals()
	_map = target_map
	_psicose = target_psicose
	_weather = target_weather
	_preview_hint_cache.clear()
	if _weather != null and is_instance_valid(_weather):
		if not _weather.rare_event_started.is_connected(_on_weather_rare_event_changed):
			_weather.rare_event_started.connect(_on_weather_rare_event_changed)
		if not _weather.rare_event_ended.is_connected(_on_weather_rare_event_changed):
			_weather.rare_event_ended.connect(_on_weather_rare_event_changed)
	if _psicose != null:
		var allow_pred: bool = true if active_mission == null else active_mission.allow_predator_and_cut
		_psicose.set_mission_predator_and_cut_allowed(allow_pred)
	if active_mission != null and active_wreck == null:
		_bind_active_mission_to_world()
	mission_board_updated.emit()


func _disconnect_weather_signals() -> void:
	if _weather != null and is_instance_valid(_weather):
		if _weather.rare_event_started.is_connected(_on_weather_rare_event_changed):
			_weather.rare_event_started.disconnect(_on_weather_rare_event_changed)
		if _weather.rare_event_ended.is_connected(_on_weather_rare_event_changed):
			_weather.rare_event_ended.disconnect(_on_weather_rare_event_changed)


func _on_weather_rare_event_changed(_event_type: int, _day_count: int) -> void:
	# Não cancela active_mission se o jogador já aceitou uma missão sazonal.
	_preview_hint_cache.clear()
	mission_board_updated.emit()


func set_debug_seasonal_tag_override(tag: String) -> void:
	var clean: String = tag.strip_edges().to_lower()
	if debug_seasonal_tag_override == clean:
		return
	debug_seasonal_tag_override = clean
	mission_board_updated.emit()


func get_active_seasonal_tag() -> String:
	if not debug_seasonal_tag_override.is_empty():
		return debug_seasonal_tag_override
	if _weather != null and is_instance_valid(_weather):
		var ev: int = _weather.get_active_rare_event()
		if ev == WeatherSystem.RareEventType.SOLAR_ECLIPSE:
			return "solar_eclipse"
		if ev == WeatherSystem.RareEventType.BLOOD_MOON:
			return "blood_moon"
	return ""


func is_seasonal_mission_available(mission: MissionData) -> bool:
	if mission == null:
		return false
	if mission.category != MissionData.MissionCategory.SEASONAL:
		return true
	if show_seasonal_debug:
		return true
	if active_mission != null and active_mission.mission_id == mission.mission_id:
		return true
	var active_tag: String = get_active_seasonal_tag()
	if active_tag.is_empty():
		return false
	return mission.availability_tag.strip_edges().to_lower() == active_tag


func get_matched_seasonal_count() -> int:
	var count: int = 0
	for mission: MissionData in available_missions:
		if mission != null and mission.category == MissionData.MissionCategory.SEASONAL and is_seasonal_mission_available(mission):
			count += 1
	return count


func bind_systems(target_boat: Boat, target_ocean: Ocean, target_player: Player = null) -> void:
	_boat = target_boat
	_ocean = target_ocean
	_player = target_player

	if _boat != null and _boat.has_method(&"get_tether_reel"):
		var reel: TetherReel = _boat.get_tether_reel()
		if reel != null and not reel.heavy_target_rescued.is_connected(_on_heavy_target_rescued):
			reel.heavy_target_rescued.connect(_on_heavy_target_rescued)

	if _ocean != null and _ocean.seabed_node != null:
		if not _ocean.seabed_node.seabed_ready.is_connected(resnap_idle_targets):
			_ocean.seabed_node.seabed_ready.connect(resnap_idle_targets)

	_discover_scene_targets()
	resnap_idle_targets()


func _discover_scene_targets() -> void:
	if not is_inside_tree():
		return
	for node: Node in get_tree().get_nodes_in_group(&"rescue_target"):
		if node is RescueTarget:
			register_target(node as RescueTarget)


func register_target(target: RescueTarget) -> void:
	if target == null or not is_instance_valid(target):
		return
	if not _targets.has(target):
		_targets.append(target)
		target_registered.emit(target)


func register_rescue(target: RescueTarget) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	register_target(target)

	var id: int = target.get_instance_id()
	if _rescued_lookup.has(id):
		return false

	_rescued_lookup[id] = true
	rescued_count = _rescued_lookup.size()
	var total: int = maxi(_targets.size(), 1)
	mission_progress_ratio = clampf(float(rescued_count) / float(total), 0.0, 1.0)

	target_rescued.emit(target, rescued_count, _targets.size())
	if rescued_count >= _targets.size() and not _targets.is_empty():
		all_targets_rescued.emit()
	return true


func resnap_idle_targets() -> void:
	if _ocean == null or not is_instance_valid(_ocean):
		return
	var max_reach: float = 0.0
	if _boat != null and _boat.has_method(&"get_tether_reel"):
		var reel: TetherReel = _boat.get_tether_reel()
		if reel != null:
			max_reach = maxf(reel.max_length - 4.0, 12.0)

	for target: RescueTarget in _targets:
		if not is_instance_valid(target) or target.state != RescueTarget.TargetState.IDLE_SUBMERGED:
			continue
		if target == _active_mission_target:
			if target.is_surface_floating:
				target.global_position.y = _ocean.get_wave_height(target.global_position) + target.surface_float_offset_y
			else:
				target.global_position.y = _ocean.get_seabed_height(target.global_position) + target.seabed_rest_offset_y
			active_target_position = target.global_position
			_refresh_debug_gizmo()
		elif target.snap_to_seabed_on_ready:
			target.snap_to_seabed(_ocean, _boat, max_reach)


func get_rescued_count() -> int:
	return rescued_count


func get_total_target_count() -> int:
	return _targets.size()


func get_next_cargo_stow_slot() -> int:
	return rescued_count


func _on_heavy_target_rescued(target: RescueTarget) -> void:
	register_rescue(target)
	if active_mission != null and target == _active_mission_target:
		complete_active_mission(&"normal")


func is_mission_active() -> bool:
	return mission_active


func get_mission_progress_ratio() -> float:
	return clampf(mission_progress_ratio, 0.0, 1.0)


func set_mission_state(active: bool, progress_ratio: float = 0.0) -> void:
	mission_active = active
	mission_progress_ratio = clampf(progress_ratio, 0.0, 1.0)


func is_mission_completed(mission_id: StringName) -> bool:
	return completed_mission_ids.has(mission_id)


func is_story_mission_unlocked(mission: MissionData) -> bool:
	if mission == null:
		return false
	if mission.category != MissionData.MissionCategory.STORY:
		return true
	for other: MissionData in available_missions:
		if other == null or other.category != MissionData.MissionCategory.STORY:
			continue
		if other.order_index < mission.order_index and not is_mission_completed(other.mission_id):
			return false
	return true


func get_visible_board_missions() -> Array[MissionData]:
	_ensure_default_missions()
	var story_list: Array[MissionData] = []
	var seasonal_list: Array[MissionData] = []

	for mission: MissionData in available_missions:
		if mission == null:
			continue
		match mission.category:
			MissionData.MissionCategory.STORY:
				if is_mission_completed(mission.mission_id) or is_story_mission_unlocked(mission):
					story_list.append(mission)
			MissionData.MissionCategory.SEASONAL:
				if is_seasonal_mission_available(mission):
					seasonal_list.append(mission)
			MissionData.MissionCategory.SIDE:
				story_list.append(mission)

	story_list.sort_custom(func(a: MissionData, b: MissionData) -> bool: return a.order_index < b.order_index)
	seasonal_list.sort_custom(func(a: MissionData, b: MissionData) -> bool: return a.order_index < b.order_index)

	var combined: Array[MissionData] = []
	combined.append_array(story_list)
	combined.append_array(seasonal_list)
	return combined


func accept_mission(mission: MissionData) -> bool:
	if mission == null:
		return false
	if is_mission_completed(mission.mission_id):
		return false
	if mission.category == MissionData.MissionCategory.STORY and not is_story_mission_unlocked(mission):
		return false
	if mission.category == MissionData.MissionCategory.SEASONAL and not is_seasonal_mission_available(mission):
		return false
	if active_mission != null:
		_clear_active_mission_binding(true)
	active_mission = mission
	mission_active = true
	mission_progress_ratio = 0.0
	_bind_active_mission_to_world()
	mission_accepted.emit(mission)
	mission_board_updated.emit()
	return true


func complete_active_mission(tier: StringName = &"normal") -> int:
	if active_mission == null:
		return 0
	var finished: MissionData = active_mission
	var payout: int = 0
	if _economy != null:
		payout = _economy.apply_mission_payout(tier, finished)
	if not completed_mission_ids.has(finished.mission_id):
		completed_mission_ids.append(finished.mission_id)
	_clear_active_mission_binding(false)
	active_mission = null
	mission_active = false
	mission_progress_ratio = 1.0
	mission_completed.emit(finished, tier, payout)
	mission_board_updated.emit()
	return payout


func clear_active_mission() -> void:
	if active_mission == null and active_wreck == null and _active_mission_target == null:
		return
	_clear_active_mission_binding(true)
	active_mission = null
	mission_active = false
	mission_progress_ratio = 0.0
	mission_board_updated.emit()


func on_world_regenerated() -> void:
	_preview_hint_cache.clear()
	if active_mission != null:
		_clear_active_mission_binding(true)
		_bind_active_mission_to_world()
	mission_board_updated.emit()


func get_mission_area_hint_for_board(mission: MissionData) -> String:
	if mission == null:
		return ""
	if active_mission != null and active_mission.mission_id == mission.mission_id and not active_area_hint.is_empty():
		return active_area_hint
	var key: StringName = mission.mission_id
	if _preview_hint_cache.has(key):
		return str(_preview_hint_cache[key])
	if _map != null and is_instance_valid(_map):
		var spawner: WreckSpawner = _map.get_wreck_spawner()
		var landmarks: MapLandmarkRegistry = _map.get_landmark_registry()
		if spawner != null and landmarks != null and spawner.get_total_wreck_count() > 0:
			var sel: Dictionary = spawner.select_wreck_for_mission(mission, _map.get_world_seed(), _resolve_tether_max_length())
			var wreck: WreckData = sel.get("wreck", null) as WreckData
			if wreck != null:
				var circle: Dictionary = _compute_uncertainty_circle(mission, wreck, _map.get_world_seed())
				var center: Vector3 = circle["center"] as Vector3
				var hint_txt: String = landmarks.build_area_hint(center, int(wreck.biome))
				if not hint_txt.is_empty():
					_preview_hint_cache[key] = hint_txt
					return hint_txt
	return mission.get_area_hint()


func get_active_mission_target() -> RescueTarget:
	return _active_mission_target if _active_mission_target != null and is_instance_valid(_active_mission_target) else null


func get_distance_to_active_target(from_pos: Vector3) -> float:
	if active_mission == null:
		return -1.0
	var target_pos: Vector3 = active_target_position
	var t_node: RescueTarget = get_active_mission_target()
	if t_node != null:
		target_pos = t_node.global_position
	return Vector2(from_pos.x - target_pos.x, from_pos.z - target_pos.z).length()


func get_active_target_depth() -> float:
	if active_mission == null:
		return 0.0
	if active_mission.is_surface_only:
		return 0.0
	if active_wreck != null:
		return maxf(active_wreck.depth, 0.0)
	if _ocean != null:
		return maxf(_ocean.get_depth_at(active_target_position.x, active_target_position.z), 0.0)
	return 0.0


func set_debug_target_gizmo_enabled(enabled: bool) -> void:
	_debug_gizmo_enabled = enabled
	_refresh_debug_gizmo()


func is_debug_target_gizmo_enabled() -> bool:
	return _debug_gizmo_enabled


func _bind_active_mission_to_world() -> void:
	if active_mission == null:
		return
	var mission: MissionData = active_mission
	if _psicose != null and is_instance_valid(_psicose):
		_psicose.set_mission_predator_and_cut_allowed(mission.allow_predator_and_cut)

	if _map == null or not is_instance_valid(_map):
		active_area_hint = mission.get_area_hint()
		return

	var spawner: WreckSpawner = _map.get_wreck_spawner()
	var landmarks: MapLandmarkRegistry = _map.get_landmark_registry()
	if spawner == null or spawner.get_total_wreck_count() == 0:
		active_area_hint = mission.get_area_hint()
		return

	var world_seed: int = _map.get_world_seed()
	var tether_max: float = _resolve_tether_max_length()
	var selection: Dictionary = spawner.select_wreck_for_mission(mission, world_seed, tether_max)
	var wreck: WreckData = selection.get("wreck", null) as WreckData
	if wreck == null:
		push_warning("[Objectives] Nenhum destroço disponível para a missão %s." % String(mission.mission_id))
		active_area_hint = mission.get_area_hint()
		return

	if bool(selection.get("used_fallback", false)):
		push_warning(
			"[Objectives] Fallback de destroço na missão %s: %s (wreck=%s, depth=%.1fm)" % [
				String(mission.mission_id),
				str(selection.get("reason", "unknown")),
				String(wreck.wreck_id),
				wreck.depth,
			]
		)

	active_wreck = wreck
	active_wreck.is_mission_site = true

	var circle: Dictionary = _compute_uncertainty_circle(mission, wreck, world_seed)
	active_search_center = circle["center"] as Vector3
	active_search_radius = float(circle["radius"])

	if landmarks != null and is_instance_valid(landmarks):
		active_area_hint = landmarks.build_area_hint(active_search_center, int(wreck.biome))
	else:
		active_area_hint = mission.get_area_hint()
	_preview_hint_cache[mission.mission_id] = active_area_hint

	_spawn_mission_target(mission, wreck)
	_refresh_debug_gizmo()
	search_area_updated.emit(active_search_center, active_search_radius, active_area_hint)


func _compute_uncertainty_circle(mission: MissionData, wreck: WreckData, world_seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int((absi(world_seed) * 1664525 + absi(String(mission.mission_id).hash()) * 31337 + 1013904223) & 0x7FFFFFFF)
	var min_r: float = maxf(mission.search_radius_min, 12.0)
	var max_r: float = maxf(mission.search_radius_max, min_r + 2.0)
	var radius: float = rng.randf_range(min_r, max_r)
	var offset_frac: float = rng.randf_range(0.20, 0.65)
	var angle: float = rng.randf_range(0.0, TAU)
	var center := Vector3(
		wreck.position.x + cos(angle) * radius * offset_frac,
		0.0,
		wreck.position.z + sin(angle) * radius * offset_frac
	)
	return {"center": center, "radius": radius, "offset_frac": offset_frac}


func _spawn_mission_target(mission: MissionData, wreck: WreckData) -> void:
	var parent_node: Node = get_parent() if get_parent() != null else self
	var target: RescueTarget = RESCUE_TARGET_SCRIPT.new() as RescueTarget
	target.name = "MissionTarget_%s" % String(mission.mission_id)
	target.target_id = StringName("mission_target_%s" % String(mission.mission_id))
	target.is_heavy = true
	target.stow_on_boat_deck = true
	target.snap_to_seabed_on_ready = false
	target.is_surface_floating = mission.is_surface_only

	if mission.is_surface_only:
		target.display_name_key = "objectives.targets.adrift_fisherman"
		target.display_name = "Pescador à Deriva"
	elif mission.order_index == 2:
		target.display_name_key = "objectives.targets.heavy_black_box"
		target.display_name = "Caixa Preta Pesada"
	elif mission.category == MissionData.MissionCategory.SEASONAL:
		target.display_name_key = "objectives.targets.seasonal_salvage"
		target.display_name = "Registro da Lua de Sangue"
	else:
		target.display_name_key = "objectives.targets.missing_crew"
		target.display_name = "Tripulante Desaparecido"

	var spawn_y: float = wreck.position.y
	if _ocean != null and is_instance_valid(_ocean):
		if mission.is_surface_only:
			spawn_y = _ocean.get_wave_height(wreck.position) + target.surface_float_offset_y
		else:
			spawn_y = _ocean.get_seabed_height(wreck.position) + target.seabed_rest_offset_y

	parent_node.add_child(target)
	target.global_position = Vector3(wreck.position.x, spawn_y, wreck.position.z)
	if mission.is_surface_only:
		target.configure_surface_mode(_ocean, true)
	else:
		target.configure_surface_mode(_ocean, false)

	_active_mission_target = target
	active_target_position = target.global_position
	register_target(target)


func _clear_active_mission_binding(free_if_unrescued: bool) -> void:
	if _active_mission_target != null and is_instance_valid(_active_mission_target):
		var t_node: RescueTarget = _active_mission_target
		if _boat != null and _boat.has_method(&"get_tether_reel"):
			var reel: TetherReel = _boat.get_tether_reel()
			if reel != null and reel.get_attached_heavy_target() == t_node:
				reel.force_release_all(&"mission_cleared")
		t_node.set_collision_enabled_safe(true)
		if free_if_unrescued and not t_node.is_rescued():
			_targets.erase(t_node)
			_rescued_lookup.erase(t_node.get_instance_id())
			if t_node.get_parent() != null:
				t_node.get_parent().remove_child(t_node)
			t_node.queue_free()
	_active_mission_target = null

	if active_wreck != null:
		active_wreck.is_mission_site = false
	active_wreck = null
	active_search_center = Vector3.ZERO
	active_search_radius = 0.0
	active_area_hint = ""
	active_target_position = Vector3.ZERO

	if _psicose != null and is_instance_valid(_psicose):
		_psicose.set_mission_predator_and_cut_allowed(true)
	_refresh_debug_gizmo()
	mission_cleared.emit()


func _refresh_debug_gizmo() -> void:
	var should_show: bool = _debug_gizmo_enabled and active_mission != null
	if not should_show:
		if _debug_gizmo_node != null and is_instance_valid(_debug_gizmo_node):
			_debug_gizmo_node.visible = false
		return

	if _debug_gizmo_node == null or not is_instance_valid(_debug_gizmo_node):
		var parent_node: Node = get_parent() if get_parent() != null else self
		_debug_gizmo_node = Node3D.new()
		_debug_gizmo_node.name = "DebugMissionTargetGizmo"

		var gizmo_mat := StandardMaterial3D.new()
		gizmo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gizmo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gizmo_mat.albedo_color = Color(1.0, 0.25, 0.85, 0.72)
		gizmo_mat.no_depth_test = true

		var pillar := MeshInstance3D.new()
		pillar.name = "TargetPillar"
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.14
		cyl.bottom_radius = 0.14
		cyl.height = 42.0
		cyl.radial_segments = 6
		pillar.mesh = cyl
		pillar.position = Vector3(0.0, 21.0, 0.0)
		pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pillar.material_override = gizmo_mat
		_debug_gizmo_node.add_child(pillar)

		var ring := MeshInstance3D.new()
		ring.name = "TargetRing"
		var torus := TorusMesh.new()
		torus.inner_radius = 0.9
		torus.outer_radius = 1.25
		torus.rings = 12
		torus.ring_segments = 6
		ring.mesh = torus
		ring.position = Vector3(0.0, 0.4, 0.0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.material_override = gizmo_mat
		_debug_gizmo_node.add_child(ring)

		parent_node.add_child(_debug_gizmo_node)

	var pos: Vector3 = active_target_position
	var t_node: RescueTarget = get_active_mission_target()
	if t_node != null:
		pos = t_node.global_position
	_debug_gizmo_node.global_position = pos
	_debug_gizmo_node.visible = true


func _resolve_tether_max_length() -> float:
	if _boat != null and _boat.has_method(&"get_tether_reel"):
		var reel: TetherReel = _boat.get_tether_reel()
		if reel != null:
			return reel.max_length
	return 25.0


func set_show_seasonal_debug(enabled: bool) -> void:
	if show_seasonal_debug == enabled:
		return
	show_seasonal_debug = enabled
	mission_board_updated.emit()
