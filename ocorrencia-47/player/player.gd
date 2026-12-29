class_name Player
extends CharacterBody3D
## Controlador raiz do jogador; delega entrada e física ao estado ativo da FSM.

signal vendor_interact_requested()
signal mission_board_interact_requested()

const STAND_COLLISION_RADIUS: float = 0.28
const STAND_COLLISION_HEIGHT: float = 1.78
const STAND_COLLISION_Y: float = 0.89
const SWIM_COLLISION_RADIUS: float = 0.30
const SWIM_COLLISION_HEIGHT: float = 1.15
const SWIM_COLLISION_Y: float = 0.65

@export var boat: Boat = null
@export var ocean: Ocean = null

@onready var collision_shape: CollisionShape3D = $CollisionShape3D as CollisionShape3D
@onready var camera_rig: CameraRig = $CameraRig as CameraRig
@onready var tether_cable: TetherCable = $TetherCable as TetherCable
@onready var oxygen_system: OxygenSystem = $OxygenSystem as OxygenSystem
@onready var state_machine: PlayerStateMachine = $StateMachine as PlayerStateMachine
@onready var interaction_detector: Area3D = $InteractionDetector as Area3D
@onready var tether_attach_point: Marker3D = $TetherAttachPoint as Marker3D
@onready var item_controller: PlayerItemController = get_node_or_null(NodePath("ItemController")) as PlayerItemController
@onready var visual_controller: PlayerVisualController = get_node_or_null(NodePath("PlayerVisual")) as PlayerVisualController

var is_dead: bool = false
var input_blocked: bool = false


func _ready() -> void:
	add_to_group(&"player")
	process_physics_priority = 0
	if boat == null:
		boat = get_tree().get_first_node_in_group(&"boat") as Boat
	if ocean == null:
		ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean
	_bind_tether_reel()


func set_input_blocked(blocked: bool) -> void:
	# Bloqueia apenas a leitura de controles; a física (gravidade, flutuabilidade,
	# acoplamento ao barco e move_and_slide) continua rodando normalmente.
	input_blocked = blocked


func get_move_input() -> Vector2:
	if input_blocked:
		return Vector2.ZERO
	return Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_backward")


func get_vertical_input() -> float:
	if input_blocked:
		return 0.0
	return Input.get_axis(&"swim_down", &"swim_up")


func is_action_held(action: StringName) -> bool:
	return not input_blocked and Input.is_action_pressed(action)


func is_action_just_held(action: StringName) -> bool:
	return not input_blocked and Input.is_action_just_pressed(action)


func _unhandled_input(event: InputEvent) -> void:
	if input_blocked:
		return
	if camera_rig != null:
		camera_rig.handle_input(event)
	if is_dead:
		return
	if item_controller != null:
		item_controller.handle_input(event)
	if state_machine != null:
		state_machine.handle_input(event)


func _process(delta: float) -> void:
	if state_machine != null and not is_dead:
		state_machine.process(delta)


func _physics_process(delta: float) -> void:
	if is_dead:
		velocity = Vector3.ZERO
		return
	if state_machine != null:
		state_machine.physics_process(delta)


func set_boat(target_boat: Boat) -> void:
	boat = target_boat
	_bind_tether_reel()


func _bind_tether_reel() -> void:
	if tether_cable != null:
		if tether_attach_point != null:
			tether_cable.set_attach_target(tether_attach_point)
		if boat != null and boat.has_method(&"get_tether_reel"):
			tether_cable.set_tether_reel(boat.get_tether_reel())


func set_swim_collision_profile(swimming: bool) -> void:
	if collision_shape == null:
		return
	var cap: CapsuleShape3D = collision_shape.shape as CapsuleShape3D
	if cap == null:
		return
	if swimming:
		cap.radius = SWIM_COLLISION_RADIUS
		cap.height = SWIM_COLLISION_HEIGHT
		collision_shape.position = Vector3(0.0, SWIM_COLLISION_Y, 0.0)
	else:
		cap.radius = STAND_COLLISION_RADIUS
		cap.height = STAND_COLLISION_HEIGHT
		collision_shape.position = Vector3(0.0, STAND_COLLISION_Y, 0.0)


func get_tether_attach_global_position() -> Vector3:
	if tether_attach_point != null:
		return tether_attach_point.global_position
	return global_position + Vector3(0.0, 0.98, 0.0)


func set_ocean(target_ocean: Ocean) -> void:
	ocean = target_ocean


func bind_world_systems(target_weather: WeatherSystem, target_psicose: PsicoseManager) -> void:
	if item_controller != null:
		item_controller.bind_world_systems(target_weather, target_psicose)


func get_move_speed_multiplier() -> float:
	if item_controller != null:
		return item_controller.get_move_speed_multiplier()
	return 1.0


func get_water_height() -> float:
	if ocean == null:
		ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean
	if ocean == null:
		return 0.0
	return ocean.get_wave_height(global_position)


func is_head_underwater() -> bool:
	if state_machine == null or not state_machine.is_swimming():
		return false
	var eye_height: float = camera_rig.swim_eye_height if camera_rig != null else 1.10
	return (global_position.y + eye_height) < get_water_height() - 0.03


func is_crank_minigame_active() -> bool:
	return tether_cable != null and tether_cable.is_crank_minigame_active()


func on_drowned() -> void:
	is_dead = true
	velocity = Vector3.ZERO
	if tether_cable != null:
		tether_cable.cancel_emergency_pull(&"player_drowned")
		var crank: WinchCrankController = tether_cable.get_crank_controller()
		if crank != null and crank.is_active():
			crank.cancel_crank(&"player_drowned")
		if tether_cable.is_winching_heavy_target():
			tether_cable.force_release_all(&"player_drowned")
	if item_controller != null:
		item_controller.on_player_drowned()


func respawn_on_boat() -> void:
	is_dead = false
	velocity = Vector3.ZERO
	if item_controller != null:
		item_controller.on_player_respawned()
	if tether_cable != null:
		tether_cable.cancel_emergency_pull(&"player_respawn")
		var crank: WinchCrankController = tether_cable.get_crank_controller()
		if crank != null and crank.is_active():
			crank.cancel_crank(&"player_respawn")
		tether_cable.force_release_all(&"player_respawn")
		tether_cable.reset_winch_motor()
	if state_machine != null:
		state_machine.is_linked = false
		state_machine.has_tether_attached = false
		state_machine.transition_to(&"Walking")
	if boat != null:
		global_position = boat.get_deck_spawn_global_position()


func is_on_boat() -> bool:
	if boat == null:
		return false
	var local_pos: Vector3 = boat.to_local(global_position)
	if not boat.is_local_point_on_deck(local_pos, false):
		return false
	for i: int in range(get_slide_collision_count()):
		var col: KinematicCollision3D = get_slide_collision(i)
		if col != null and col.get_collider() == boat.collision_body:
			if col.get_normal().dot(Vector3.UP) >= 0.55:
				return true
	return boat.is_local_point_on_deck(local_pos, true)


func is_touching_walkable_surface() -> bool:
	if is_on_floor():
		return true
	for i: int in range(get_slide_collision_count()):
		var col: KinematicCollision3D = get_slide_collision(i)
		if col != null and col.get_normal().dot(Vector3.UP) >= 0.65:
			return true
	return false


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


func get_nearby_heavy_rescue_target(include_tethered: bool = false) -> RescueTarget:
	if interaction_detector == null:
		return null
	var best_target: RescueTarget = null
	var best_dist_sq: float = INF
	var overlapping: Array[Area3D] = interaction_detector.get_overlapping_areas()
	for area: Area3D in overlapping:
		if area == null or not area.is_in_group(&"heavy_rescue_target"):
			continue
		var target_node: Variant = area.get_meta(&"rescue_target", null)
		var rescue_target: RescueTarget = target_node as RescueTarget
		if rescue_target == null and area.get_parent() is RescueTarget:
			rescue_target = area.get_parent() as RescueTarget
		if rescue_target == null or not is_instance_valid(rescue_target) or not rescue_target.is_heavy:
			continue
		var valid_state: bool = rescue_target.can_attach_tether() or (include_tethered and rescue_target.is_tethered())
		if not valid_state:
			continue
		var d_sq: float = global_position.distance_squared_to(rescue_target.get_tether_attach_global_position())
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_target = rescue_target
	return best_target


func get_dock_hub() -> DockHub:
	if is_inside_tree():
		return get_tree().get_first_node_in_group(&"dock_hub") as DockHub
	return null


func try_dock_transfer() -> bool:
	var dock: DockHub = get_dock_hub()
	if dock == null or boat == null:
		return false
	if not dock.is_boat_docked(boat):
		return false

	if is_on_boat():
		boat.stop_autopilot()
		if tether_cable != null:
			var crank: WinchCrankController = tether_cable.get_crank_controller()
			if crank != null and crank.is_active():
				crank.cancel_crank(&"dock_disembark")
		global_position = dock.get_disembark_global_position()
		velocity = Vector3.ZERO
		if state_machine != null:
			state_machine.transition_to(&"Walking")
		return true

	if tether_cable != null:
		var crank_b: WinchCrankController = tether_cable.get_crank_controller()
		if crank_b != null and crank_b.is_active():
			crank_b.cancel_crank(&"dock_board")
	global_position = boat.get_deck_spawn_global_position()
	velocity = Vector3.ZERO
	if state_machine != null:
		state_machine.transition_to(&"Walking")
	return true


func get_nearby_interaction_group() -> StringName:
	var overlapping: Array[Area3D] = []
	var walking: bool = state_machine != null and state_machine.get_main_state() == PlayerStateMachine.MainState.WALKING
	if interaction_detector != null:
		overlapping = interaction_detector.get_overlapping_areas()
		for area: Area3D in overlapping:
			if area.is_in_group(&"boat_control_panel"):
				return &"boat_control_panel"
		if walking and not is_on_boat():
			for area: Area3D in overlapping:
				if area.is_in_group(&"dock_vendor"):
					return &"dock_vendor"
			for area: Area3D in overlapping:
				if area.is_in_group(&"dock_mission_board"):
					return &"dock_mission_board"

	if boat != null and boat.has_method(&"get_tether_reel"):
		var reel: TetherReel = boat.get_tether_reel()
		if reel != null:
			var crank: WinchCrankController = reel.get_crank_controller()
			var motor: WinchMotorController = reel.get_motor_controller()
			var in_crank: bool = crank != null and crank.is_player_in_area(self)
			var in_winch: bool = reel.is_player_in_activation_shape(self)
			var motor_is_broken: bool = motor != null and motor.motor_broken
			if walking and (in_crank or in_winch):
				if crank != null and crank.is_active():
					return &"boat_winch_crank"
				if crank != null and crank.is_cable_cut() and in_crank:
					return &"boat_winch_crank"
				if reel.is_attached_to_heavy_target() and motor_is_broken:
					return &"boat_winch_crank"
			if in_winch:
				return &"boat_tether_winch"
			if in_crank and walking and reel.is_attached_to_heavy_target():
				return &"boat_tether_winch"

	for area: Area3D in overlapping:
		if area.is_in_group(&"boat_ladder"):
			return &"boat_ladder"

	if walking:
		var dock: DockHub = get_dock_hub()
		if dock != null and boat != null and dock.is_boat_docked(boat):
			for area: Area3D in overlapping:
				if area.is_in_group(&"dock_berth"):
					return &"dock_berth"
			if is_on_boat() and global_position.distance_to(dock.get_disembark_global_position()) <= 9.5:
				return &"dock_berth"

	if get_nearby_heavy_rescue_target(true) != null:
		return &"heavy_rescue_target"
	return &""
