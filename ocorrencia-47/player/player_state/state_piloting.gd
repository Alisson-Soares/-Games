class_name StatePiloting
extends PlayerState
## Controle do leme/painel da cabine, piloto automático e alternância de câmera.


func enter() -> void:
	if player != null:
		player.velocity = Vector3.ZERO
		if player.boat != null:
			player.global_position = player.boat.get_pilot_stand_global_position()
	if state_machine != null:
		state_machine.set_sprinting(false)


func exit() -> void:
	if player != null and player.boat != null:
		player.boat.clear_pilot_input()


func handle_input(event: InputEvent) -> void:
	if player == null or state_machine == null:
		return
	if event.is_action_pressed(&"interact"):
		state_machine.transition_to(&"Walking")
	elif event.is_action_pressed(&"toggle_camera"):
		state_machine.toggle_pilot_camera_mode()
	elif event.is_action_pressed(&"panel_click"):
		if player.boat != null:
			player.boat.toggle_autopilot()
			state_machine.substate_changed.emit()


func physics_process(_delta: float) -> void:
	if player == null or player.boat == null:
		return

	player.velocity = Vector3.ZERO
	player.global_position = player.boat.get_pilot_stand_global_position()
	if player.camera_rig != null:
		var delta_yaw: float = player.boat.get_last_frame_delta_yaw()
		if not is_zero_approx(delta_yaw):
			player.camera_rig.add_yaw_offset(delta_yaw)

	var input_dir: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_backward")
	var throttle: float = clampf(-input_dir.y, -1.0, 1.0)
	var steer: float = clampf(-input_dir.x, -1.0, 1.0)
	player.boat.set_pilot_input(throttle, steer)
