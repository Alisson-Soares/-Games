class_name Ocean
extends Node3D
## Orquestrador do oceano e interface pública de altura, normal e corrente.

@onready var waves_node: OceanWavesNode = $OceanStateMachine/WavesNode as OceanWavesNode


func _ready() -> void:
	add_to_group(&"ocean")


func get_wave_height(world_position: Vector3) -> float:
	if waves_node == null:
		return global_position.y
	return waves_node.get_wave_height(world_position, global_position.y)


func get_wave_normal(world_position: Vector3) -> Vector3:
	if waves_node == null:
		return Vector3.UP
	return waves_node.get_wave_normal(world_position)


func get_wave_displacement(world_position: Vector3) -> Vector3:
	if waves_node == null:
		return Vector3.ZERO
	return waves_node.get_wave_displacement(world_position)


func get_wave_time() -> float:
	if waves_node == null:
		return 0.0
	return waves_node.wave_time


func get_current_velocity(_world_position: Vector3) -> Vector3:
	return Vector3.ZERO
