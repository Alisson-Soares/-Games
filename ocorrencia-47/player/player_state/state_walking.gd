class_name StateWalking
extends PlayerState
## Locomoção a pé (andar/correr) sobre barco, doca e superfícies sólidas.

@export var walk_speed: float = 3.5
@export var sprint_speed: float = 6.0
@export var jump_velocity: float = 4.5
@export var gravity: float = 14.0
@export var water_enter_submersion: float = 0.22


func enter() -> void:
	if player != null:
		player.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
		if player.tether_cable != null:
			player.tether_cable.set_linked(false)
	if state_machine != null:
		state_machine.set_sprinting(false)


func exit() -> void:
	if state_machine != null:
		state_machine.set_sprinting(false)


func handle_input(event: InputEvent) -> void:
	if player == null or state_machine == null:
		return
	if event.is_action_pressed(&"interact"):
		var target_group: StringName = player.get_nearby_interaction_group()
		if target_group == &"boat_control_panel":
			state_machine.transition_to(&"Piloting")
		elif target_group == &"boat_tether_winch":
			state_machine.toggle_tether_attached()


func physics_process(delta: float) -> void:
	if player == null or state_machine == null:
		return

	var on_boat: bool = player.is_on_boat()
	if on_boat:
		player.apply_boat_coupling(player.is_on_floor() or player.velocity.y <= 0.0)

	var input_dir: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_backward")
	var cam_yaw: float = player.camera_rig.get_look_yaw() if player.camera_rig != null else player.rotation.y
	var yaw_basis := Basis(Vector3.UP, cam_yaw)

	var wish_dir: Vector3 = yaw_basis * Vector3(input_dir.x, 0.0, input_dir.y)
	wish_dir.y = 0.0
	if wish_dir.length_squared() > 0.0001:
		wish_dir = wish_dir.normalized()
	else:
		wish_dir = Vector3.ZERO

	var sprinting: bool = Input.is_action_pressed(&"sprint") and wish_dir != Vector3.ZERO
	state_machine.set_sprinting(sprinting)
	var current_speed: float = sprint_speed if sprinting else walk_speed

	player.velocity.x = wish_dir.x * current_speed
	player.velocity.z = wish_dir.z * current_speed

	var jumping: bool = false
	if player.is_on_floor():
		if Input.is_action_just_pressed(&"jump"):
			player.velocity.y = jump_velocity
			jumping = true
		elif player.velocity.y < 0.0 or on_boat:
			player.velocity.y = -0.5 if on_boat else -0.1
	else:
		player.velocity.y -= gravity * delta

	player.move_and_slide()
	if on_boat and not jumping and player.velocity.y <= 0.0:
		player.apply_floor_snap()

	var water_y: float = player.get_water_height()
	var blocked_by_boat: bool = player.ocean != null and player.ocean.is_point_blocked_by_boat(player.global_position)
	if not player.is_on_boat() and not blocked_by_boat and player.global_position.y < water_y - water_enter_submersion:
		state_machine.enter_water()
