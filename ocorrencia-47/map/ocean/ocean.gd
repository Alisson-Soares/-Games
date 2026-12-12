class_name Ocean
extends Node3D
## Orquestrador do oceano e interface pública de altura, normal, corrente e máscara do barco.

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


func update_boat_water_mask(
	enabled: bool,
	boat_global_transform: Transform3D,
	hull_min: Vector3,
	hull_max: Vector3,
	bow_taper_x: float,
	bow_tip_half_width: float,
	cabin_center_local: Vector3,
	cabin_half_extents: Vector3
) -> void:
	if waves_node != null:
		waves_node.update_boat_water_mask(
			enabled,
			boat_global_transform,
			hull_min,
			hull_max,
			bow_taper_x,
			bow_tip_half_width,
			cabin_center_local,
			cabin_half_extents
		)


func is_point_inside_cabin(world_position: Vector3) -> bool:
	if waves_node == null:
		return false
	return waves_node.is_point_inside_cabin(world_position)


func is_point_blocked_by_boat(world_position: Vector3) -> bool:
	if waves_node == null:
		return false
	return waves_node.is_point_blocked_by_boat(world_position)


func get_current_velocity(_world_position: Vector3) -> Vector3:
	return Vector3.ZERO
