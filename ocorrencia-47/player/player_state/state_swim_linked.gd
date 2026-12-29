class_name StateSwimLinked
extends PlayerState
## Nado conectado à corda (arrasto físico, velocidade reduzida e limite elástico).

@export var swim_speed: float = 3.0
@export var surface_exit_margin: float = 0.12


func enter() -> void:
	if player != null and player.tether_cable != null and player.tether_cable.is_attached_to_heavy_target():
		if state_machine != null:
			state_machine.is_linked = false
			state_machine.has_tether_attached = false
			state_machine.transition_to(&"SwimFree")
		return
	if state_machine != null:
		state_machine.is_linked = true
		state_machine.set_sprinting(false)
	if player != null:
		player.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
		player.set_swim_collision_profile(true)
		var entry_vy: float = player.velocity.y
		player.velocity = Vector3(
			player.velocity.x * 0.82,
			clampf(entry_vy * 0.72, -6.5, 1.5),
			player.velocity.z * 0.82
		)
		if player.ocean != null and player.ocean.has_method(&"notify_player_water_entry"):
			player.ocean.notify_player_water_entry(entry_vy)
		if player.tether_cable != null:
			player.tether_cable.set_linked(true)


func exit() -> void:
	if player != null and player.tether_cable != null:
		player.tether_cable.cancel_emergency_pull(&"exited_swim_linked")
		var keep_linked: bool = state_machine != null and state_machine.has_tether_attached
		player.tether_cable.set_linked(keep_linked)


func handle_input(event: InputEvent) -> void:
	if player == null or state_machine == null:
		return
	if event.is_action_pressed(&"interact"):
		var heavy_target: RescueTarget = player.get_nearby_heavy_rescue_target(false)
		if heavy_target != null and heavy_target.can_attach_tether():
			state_machine.transfer_tether_to_heavy_target(heavy_target)
			return
		if player.get_nearby_interaction_group() == &"boat_ladder" and player.boat != null:
			state_machine.start_ladder_climb()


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
	var motor: WinchMotorController = player.tether_cable.get_motor_controller() if player.tether_cable != null else null
	if motor != null and motor.is_emergency_pulling:
		desired_velocity = motor.step_emergency_pull_velocity(player, wish_dir, delta)

	if player.tether_cable != null and player.boat != null:
		var constraint: Dictionary = player.tether_cable.apply_tether_constraint_full(
			player.get_tether_attach_global_position(),
			desired_velocity,
			delta
		)
		desired_velocity = constraint["velocity"] as Vector3
		if bool(constraint["position_clamped"]):
			var attach_offset: Vector3 = player.get_tether_attach_global_position() - player.global_position
			player.global_position = (constraint["clamped_position"] as Vector3) - attach_offset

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

	if player.tether_cable != null and player.boat != null:
		var anchor_pos: Vector3 = player.boat.get_tether_anchor_global_position()
		var max_len: float = player.tether_cable.get_max_length()
		var attach_pos: Vector3 = player.get_tether_attach_global_position()
		var attach_offset: Vector3 = attach_pos - player.global_position
		var to_attach: Vector3 = attach_pos - anchor_pos
		if to_attach.length() > max_len:
			var clamped_attach: Vector3 = anchor_pos + to_attach.normalized() * max_len
			player.global_position = clamped_attach - attach_offset
			attach_pos = clamped_attach
		player.tether_cable.step_rope(attach_pos, delta)

	# Condição composta simultânea para retornar a WALKING (move.md).
	var water_y: float = player.get_water_height()
	var out_of_water: bool = player.global_position.y > water_y - surface_exit_margin and not player.is_action_held(&"swim_down")
	if out_of_water and player.is_touching_walkable_surface() and state_machine.get_main_state() != PlayerStateMachine.MainState.PILOTING:
		state_machine.exit_water_to_walking()
