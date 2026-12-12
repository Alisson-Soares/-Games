class_name Player
extends CharacterBody3D
## Controlador raiz do jogador; delega entrada e física ao estado ativo da FSM.

@export var boat: Boat = null
@export var ocean: Ocean = null

@onready var camera_rig: CameraRig = $CameraRig as CameraRig
@onready var tether_cable: TetherCable = $TetherCable as TetherCable
@onready var oxygen_system: OxygenSystem = $OxygenSystem as OxygenSystem
@onready var state_machine: PlayerStateMachine = $StateMachine as PlayerStateMachine
@onready var interaction_detector: Area3D = $InteractionDetector as Area3D


func _ready() -> void:
	add_to_group(&"player")
	process_physics_priority = 0
	if boat == null:
		boat = get_tree().get_first_node_in_group(&"boat") as Boat
	if ocean == null:
		ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean


func _unhandled_input(event: InputEvent) -> void:
	if camera_rig != null:
		camera_rig.handle_input(event)
	if state_machine != null:
		state_machine.handle_input(event)


func _process(delta: float) -> void:
	if state_machine != null:
		state_machine.process(delta)


func _physics_process(delta: float) -> void:
	if state_machine != null:
		state_machine.physics_process(delta)


func set_boat(target_boat: Boat) -> void:
	boat = target_boat


func set_ocean(target_ocean: Ocean) -> void:
	ocean = target_ocean


func get_water_height() -> float:
	if ocean == null:
		ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean
	if ocean == null:
		return 0.0
	return ocean.get_wave_height(global_position)


func is_on_boat() -> bool:
	if boat == null:
		return false
	for i: int in range(get_slide_collision_count()):
		var col: KinematicCollision3D = get_slide_collision(i)
		if col != null and col.get_collider() == boat.collision_body:
			return true
	var local_pos: Vector3 = boat.to_local(global_position)
	return (
		local_pos.x >= -3.12
		and local_pos.x <= 2.84
		and absf(local_pos.z) <= 0.96
		and local_pos.y >= -0.35
		and local_pos.y <= 1.60
	)


func apply_boat_coupling(include_vertical_tilt: bool = true) -> void:
	if boat == null:
		return
	var delta_yaw: float = boat.get_last_frame_delta_yaw()

	if include_vertical_tilt:
		global_position = boat.transform_point_from_previous_frame(global_position)
	else:
		var delta_pos: Vector3 = boat.get_last_frame_delta_position()
		if not is_zero_approx(delta_yaw):
			var offset: Vector3 = global_position - boat.global_position
			offset = offset.rotated(Vector3.UP, delta_yaw)
			global_position.x = boat.global_position.x + offset.x
			global_position.z = boat.global_position.z + offset.z
		global_position.x += delta_pos.x
		global_position.z += delta_pos.z

	if not is_zero_approx(delta_yaw) and camera_rig != null:
		camera_rig.add_yaw_offset(delta_yaw)


func get_nearby_interaction_group() -> StringName:
	if interaction_detector != null:
		var overlapping: Array[Area3D] = interaction_detector.get_overlapping_areas()
		for area: Area3D in overlapping:
			if area.is_in_group(&"boat_control_panel"):
				return &"boat_control_panel"
			if area.is_in_group(&"boat_tether_winch"):
				return &"boat_tether_winch"
			if area.is_in_group(&"boat_ladder"):
				return &"boat_ladder"
	return &""
