class_name StateWalking
extends PlayerState
## Locomoção a pé (andar/correr) sobre barco, doca e superfícies sólidas.

const MAX_BOAT_MICRO_STEP_LIMIT: float = 0.08

@export var walk_speed: float = 3.5
@export var sprint_speed: float = 6.0
@export var jump_velocity: float = 4.5
@export var gravity: float = 14.0
@export var water_enter_submersion: float = 0.55
@export_range(0.0, 0.08, 0.001) var boat_micro_step_height: float = 0.065


func enter() -> void:
	if player != null:
		player.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
		player.set_swim_collision_profile(false)
		if player.tether_cable != null:
			var keep_linked: bool = state_machine != null and state_machine.has_tether_attached
			player.tether_cable.set_linked(keep_linked)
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
		elif target_group == &"dock_vendor":
			player.vendor_interact_requested.emit()
		elif target_group == &"dock_mission_board":
			player.mission_board_interact_requested.emit()
		elif target_group == &"dock_berth":
			player.try_dock_transfer()
		elif target_group == &"boat_winch_crank":
			var crank: WinchCrankController = player.tether_cable.get_crank_controller() if player.tether_cable != null else null
			var motor: WinchMotorController = player.tether_cable.get_motor_controller() if player.tether_cable != null else null
			var cable_cut: bool = crank != null and crank.is_cable_cut()
			if not cable_cut and player.tether_cable != null and player.tether_cable.is_attached_to_heavy_target() and (motor == null or not motor.motor_broken):
				if not player.tether_cable.is_winching_heavy_target():
					if player.tether_cable.start_heavy_winch():
						state_machine.substate_changed.emit()
			elif crank != null and not crank.simplified_hold_mode:
				crank.handle_interact(player)
				state_machine.substate_changed.emit()
		elif target_group == &"boat_tether_winch":
			if player.tether_cable != null and player.tether_cable.is_attached_to_heavy_target():
				var motor: WinchMotorController = player.tether_cable.get_motor_controller()
				var crank: WinchCrankController = player.tether_cable.get_crank_controller()
				if motor != null and motor.motor_broken:
					if crank != null and not crank.simplified_hold_mode:
						crank.handle_interact(player)
						state_machine.substate_changed.emit()
				elif not player.tether_cable.is_winching_heavy_target():
					if player.tether_cable.start_heavy_winch():
						state_machine.substate_changed.emit()
			else:
				var attached: bool = state_machine.toggle_tether_attached()
				if player.tether_cable != null:
					player.tether_cable.set_linked(attached)


func physics_process(delta: float) -> void:
	if player == null or state_machine == null:
		return

	var on_boat: bool = player.is_on_boat()
	if on_boat:
		player.apply_boat_coupling(player.is_on_floor() or player.velocity.y <= 0.0)

	var input_dir: Vector2 = player.get_move_input()
	var cam_yaw: float = player.camera_rig.get_look_yaw() if player.camera_rig != null else player.rotation.y
	var yaw_basis := Basis(Vector3.UP, cam_yaw)

	var wish_dir: Vector3 = yaw_basis * Vector3(input_dir.x, 0.0, input_dir.y)
	wish_dir.y = 0.0
	if wish_dir.length_squared() > 0.0001:
		wish_dir = wish_dir.normalized()
	else:
		wish_dir = Vector3.ZERO

	var sprinting: bool = player.is_action_held(&"sprint") and wish_dir != Vector3.ZERO
	state_machine.set_sprinting(sprinting)
	var base_speed: float = sprint_speed if sprinting else walk_speed
	var current_speed: float = base_speed * player.get_move_speed_multiplier()

	var motor_pull: WinchMotorController = player.tether_cable.get_motor_controller() if player.tether_cable != null else null
	if motor_pull != null and motor_pull.is_emergency_pulling:
		var pull_vel: Vector3 = motor_pull.step_emergency_pull_velocity(player, wish_dir, delta)
		player.velocity.x = pull_vel.x
		player.velocity.z = pull_vel.z
	else:
		player.velocity.x = wish_dir.x * current_speed
		player.velocity.z = wish_dir.z * current_speed

	var jumping: bool = false
	if player.is_on_floor():
		if player.is_action_just_held(&"jump") and not player.is_crank_minigame_active():
			player.velocity.y = jump_velocity
			jumping = true
		elif player.velocity.y < 0.0 or on_boat:
			player.velocity.y = -0.5 if on_boat else -0.1
	else:
		player.velocity.y -= gravity * delta

	var was_on_floor: bool = player.is_on_floor()
	var pre_move_xform: Transform3D = player.global_transform
	player.move_and_slide()
	if on_boat and was_on_floor and not jumping and wish_dir != Vector3.ZERO and boat_micro_step_height > 0.0:
		_try_step_over_boat_micro_barrier(pre_move_xform, wish_dir, current_speed, delta)
	if on_boat and not jumping and player.velocity.y <= 0.0:
		player.apply_floor_snap()

	if player.tether_cable != null:
		var crank_ctrl: WinchCrankController = player.tether_cable.get_crank_controller()
		if crank_ctrl != null and crank_ctrl.simplified_hold_mode:
			var motor_ctrl: WinchMotorController = player.tether_cable.get_motor_controller()
			var motor_broken_now: bool = motor_ctrl != null and motor_ctrl.motor_broken
			var near_grp: StringName = player.get_nearby_interaction_group()
			var near_winch: bool = (near_grp == &"boat_winch_crank" or near_grp == &"boat_tether_winch")
			crank_ctrl.set_simplified_hold_active(motor_broken_now and player.is_action_held(&"interact") and near_winch, player)

	if (
		state_machine.has_tether_attached
		and player.tether_cable != null
		and player.boat != null
		and not player.tether_cable.is_attached_to_heavy_target()
	):
		player.tether_cable.step_rope(player.get_tether_attach_global_position(), delta)

	var should_enter: bool = false
	if player.ocean != null:
		should_enter = player.ocean.should_player_enter_water(player.global_position, player.is_on_boat())
	else:
		should_enter = not player.is_on_boat() and player.global_position.y < player.get_water_height() - water_enter_submersion
	if should_enter:
		state_machine.enter_water()


func _try_step_over_boat_micro_barrier(
	pre_move_xform: Transform3D,
	wish_dir: Vector3,
	current_speed: float,
	delta: float
) -> void:
	var desired_horiz := Vector3(wish_dir.x, 0.0, wish_dir.z) * current_speed * delta
	var desired_len: float = desired_horiz.length()
	if desired_len <= 0.0001:
		return

	var actual_horiz := Vector3(
		player.global_position.x - pre_move_xform.origin.x,
		0.0,
		player.global_position.z - pre_move_xform.origin.z
	)
	if actual_horiz.length() >= desired_len * 0.85:
		return

	var hit_step_obstacle: bool = false
	for i: int in range(player.get_slide_collision_count()):
		var col: KinematicCollision3D = player.get_slide_collision(i)
		if col == null:
			continue
		if col.get_normal().dot(Vector3.UP) < 0.55:
			var collider: Object = col.get_collider()
			if collider is Node and (collider as Node).is_in_group(&"boat_cabin_water_blocker"):
				return
			hit_step_obstacle = true
	if not hit_step_obstacle:
		return

	var step_cap: float = minf(boat_micro_step_height, MAX_BOAT_MICRO_STEP_LIMIT)
	var up_col := KinematicCollision3D.new()
	if player.test_move(pre_move_xform, Vector3.UP * step_cap, up_col):
		return

	var lifted_xform: Transform3D = pre_move_xform.translated(Vector3.UP * step_cap)
	var fwd_col := KinematicCollision3D.new()
	var probe_horiz: Vector3 = wish_dir * maxf(desired_len, 0.015)
	if player.test_move(lifted_xform, probe_horiz, fwd_col):
		return

	var advanced_xform: Transform3D = lifted_xform.translated(desired_horiz)
	var down_col := KinematicCollision3D.new()
	if not player.test_move(advanced_xform, Vector3.DOWN * (step_cap + 0.01), down_col):
		return
	if down_col.get_normal().dot(Vector3.UP) < 0.65:
		return

	var down_collider: Object = down_col.get_collider()
	if down_collider is Node and (down_collider as Node).is_in_group(&"boat_cabin_water_blocker"):
		return

	var landed_y: float = advanced_xform.origin.y + down_col.get_travel().y
	var step_rise: float = landed_y - pre_move_xform.origin.y
	if step_rise <= 0.0001 or step_rise > step_cap + 0.005:
		return

	var landed_pos := Vector3(advanced_xform.origin.x, landed_y, advanced_xform.origin.z)
	if player.boat == null or not player.boat.is_local_point_on_deck(player.boat.to_local(landed_pos), false):
		return

	player.global_position = landed_pos
	player.velocity.y = 0.0
