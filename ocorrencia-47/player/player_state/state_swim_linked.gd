class_name StateSwimLinked
extends PlayerState
## Nado conectado à corda (arrasto físico, velocidade reduzida e limite elástico).

@export var swim_speed: float = 3.0
@export var surface_exit_margin: float = 0.12


func enter() -> void:
	if state_machine != null:
		state_machine.is_linked = true
	if player != null:
		player.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
		if player.tether_cable != null:
			player.tether_cable.set_linked(true)


func exit() -> void:
	if player != null and player.tether_cable != null:
		player.tether_cable.set_linked(false)


func handle_input(event: InputEvent) -> void:
	if player == null or state_machine == null:
		return
	if event.is_action_pressed(&"interact"):
		if player.get_nearby_interaction_group() == &"boat_ladder" and player.boat != null:
			player.global_position = player.boat.get_deck_return_global_position()
			player.velocity = Vector3.ZERO
			state_machine.exit_water_to_walking()


func physics_process(delta: float) -> void:
	if player == null or state_machine == null:
		return

	var input_dir: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_backward")
	var vertical_input: float = Input.get_axis(&"swim_down", &"swim_up")

	var cam_basis: Basis = (
		player.camera_rig.get_look_basis()
		if player.camera_rig != null
		else Basis(Vector3.UP, player.rotation.y)
	)

	var wish_dir: Vector3 = (cam_basis * Vector3(input_dir.x, 0.0, input_dir.y)) + (Vector3.UP * vertical_input)
	if wish_dir.length_squared() > 0.0001:
		wish_dir = wish_dir.normalized()
	else:
		wish_dir = Vector3.ZERO

	var desired_velocity: Vector3 = wish_dir * swim_speed

	if player.tether_cable != null and player.boat != null:
		var anchor_pos: Vector3 = player.boat.get_tether_anchor_global_position()
		desired_velocity = player.tether_cable.apply_tether_constraint(
			player.global_position,
			anchor_pos,
			desired_velocity,
			delta
		)
		player.tether_cable.update_visual(anchor_pos, player.global_position + Vector3(0.0, 0.4, 0.0))

	player.velocity = desired_velocity

	var water_y: float = player.get_water_height()
	if player.global_position.y >= water_y - 0.05 and player.velocity.y > 0.0 and not player.is_on_floor():
		player.velocity.y = 0.0
		player.global_position.y = lerpf(player.global_position.y, water_y - 0.05, 0.25)

	player.move_and_slide()

	# Condição composta simultânea para retornar a WALKING (move.md).
	var out_of_water: bool = player.global_position.y > water_y - surface_exit_margin and not Input.is_action_pressed(&"swim_down")
	if out_of_water and player.is_on_floor() and state_machine.get_main_state() != PlayerStateMachine.MainState.PILOTING:
		state_machine.exit_water_to_walking()
