class_name StateSwimFree
extends PlayerState
## Nado livre 6DOF (mais rápido, sem referência ou vínculo com o barco).

@export var swim_speed: float = 4.5
@export var surface_exit_margin: float = 0.12


func enter() -> void:
	var from_linked: bool = state_machine != null and state_machine.previous_state_name == &"SwimLinked"
	if state_machine != null:
		state_machine.is_linked = false
		state_machine.set_sprinting(false)
	if player != null:
		player.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
		if not from_linked:
			var entry_vy: float = player.velocity.y
			player.velocity = Vector3(
				player.velocity.x * 0.82,
				clampf(entry_vy * 0.72, -6.5, 1.5),
				player.velocity.z * 0.82
			)
			if player.ocean != null and player.ocean.has_method(&"notify_player_water_entry"):
				player.ocean.notify_player_water_entry(entry_vy)
		if player.tether_cable != null:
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

	var input_dir: Vector2 = player.get_move_input()
	var vertical_input: float = player.get_vertical_input()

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

	var desired_velocity: Vector3 = wish_dir * (swim_speed * player.get_move_speed_multiplier())
	if player.ocean != null:
		player.velocity = player.ocean.compute_player_swim_velocity(
			player.global_position,
			player.velocity,
			desired_velocity,
			delta
		)
	else:
		player.velocity = desired_velocity

	player.move_and_slide()

	# Condição composta simultânea para retornar a WALKING (move.md):
	# 1. Sair da água; 2. Pisar em superfície sólida; 3. Não estar em PILOTING.
	var water_y: float = player.get_water_height()
	var out_of_water: bool = player.global_position.y > water_y - surface_exit_margin and not player.is_action_held(&"swim_down")
	if out_of_water and player.is_touching_walkable_surface() and state_machine.get_main_state() != PlayerStateMachine.MainState.PILOTING:
		state_machine.exit_water_to_walking()
