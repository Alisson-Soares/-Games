class_name CableCutManager
extends Node
## Eventos de risco e corte único do cabo elástico (sempre como último nível de psicose).

signal cable_cut_executed(player_position: Vector3)

@export var min_mission_progress_ratio: float = 0.30
@export var free_play_fear_threshold: float = 90.0

var has_cut_occurred: bool = false


func can_trigger_cut(
	fear: float,
	player: Player,
	objectives: ObjectivesManager
) -> bool:
	if has_cut_occurred:
		return false
	if not _has_active_tether(player):
		return false

	if objectives != null and objectives.is_mission_active():
		if objectives.active_mission != null and not objectives.active_mission.allow_predator_and_cut:
			return false
		return objectives.get_mission_progress_ratio() > min_mission_progress_ratio
	return fear > free_play_fear_threshold


func execute_cable_cut(player: Player) -> bool:
	if has_cut_occurred or not _has_active_tether(player):
		return false

	has_cut_occurred = true
	player.state_machine.cut_tether()
	cable_cut_executed.emit(player.global_position)
	return true


func _has_active_tether(player: Player) -> bool:
	if player == null or player.state_machine == null:
		return false
	if player.state_machine.is_linked:
		return true
	return player.tether_cable != null and player.tether_cable.is_attached_to_heavy_target()


func reset_session() -> void:
	has_cut_occurred = false
