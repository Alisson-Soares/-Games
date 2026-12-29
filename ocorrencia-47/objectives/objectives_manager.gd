class_name ObjectivesManager
extends Node
## Fluxo da missão atual, critérios de conclusão, falha e consulta segura de progresso.

signal target_registered(target: RescueTarget)
signal target_rescued(target: RescueTarget, rescued_count: int, total_targets: int)
signal all_targets_rescued()
signal mission_accepted(mission: MissionData)
signal mission_completed(mission: MissionData, tier: StringName, payout: int)
signal mission_board_updated()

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

var _targets: Array[RescueTarget] = []
var _rescued_lookup: Dictionary = {}
var _boat: Boat = null
var _ocean: Ocean = null
var _player: Player = null
var _economy: EconomyManager = null


func _ready() -> void:
	_ensure_default_missions()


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
		if is_instance_valid(target) and target.snap_to_seabed_on_ready and target.state == RescueTarget.TargetState.IDLE_SUBMERGED:
			target.snap_to_seabed(_ocean, _boat, max_reach)


func get_rescued_count() -> int:
	return rescued_count


func get_total_target_count() -> int:
	return _targets.size()


func get_next_cargo_stow_slot() -> int:
	return rescued_count


func _on_heavy_target_rescued(target: RescueTarget) -> void:
	register_rescue(target)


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
				if show_seasonal_debug:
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
	if mission.category == MissionData.MissionCategory.SEASONAL and not show_seasonal_debug:
		return false
	active_mission = mission
	mission_active = true
	mission_progress_ratio = 0.0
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
	active_mission = null
	mission_active = false
	mission_progress_ratio = 1.0
	mission_completed.emit(finished, tier, payout)
	mission_board_updated.emit()
	return payout


func set_show_seasonal_debug(enabled: bool) -> void:
	if show_seasonal_debug == enabled:
		return
	show_seasonal_debug = enabled
	mission_board_updated.emit()
