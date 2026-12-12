class_name ObjectivesManager
extends Node
## Fluxo da missão atual, critérios de conclusão, falha e consulta segura de progresso.

@export var mission_active: bool = false
@export_range(0.0, 1.0, 0.01) var mission_progress_ratio: float = 0.0


func is_mission_active() -> bool:
	return mission_active


func get_mission_progress_ratio() -> float:
	return clampf(mission_progress_ratio, 0.0, 1.0)


func set_mission_state(active: bool, progress_ratio: float = 0.0) -> void:
	mission_active = active
	mission_progress_ratio = clampf(progress_ratio, 0.0, 1.0)
