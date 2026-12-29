class_name PlayerStateMachine
extends Node
## Gerenciador de transições e fonte única de verdade dos estados e subestados do jogador.

signal state_changed(state_name: StringName)
signal substate_changed()
signal tether_transferred_to_target(target: RescueTarget)

enum MainState {
	WALKING,
	PILOTING,
	SWIMMING,
	CLIMBING_LADDER,
}

enum PilotCameraMode {
	CABIN_FP,
	EXTERNAL_TP,
}

@export var initial_state: PlayerState

var current_state: PlayerState = null
var previous_state_name: StringName = &""
var is_sprinting: bool = false
var has_tether_attached: bool = false
var is_linked: bool = false
var last_pilot_camera_mode: PilotCameraMode = PilotCameraMode.CABIN_FP


func _ready() -> void:
	var owner_player: Player = get_parent() as Player
	for child: Node in get_children():
		if child is PlayerState:
			var state_node: PlayerState = child as PlayerState
			state_node.player = owner_player
			state_node.state_machine = self

	if initial_state != null:
		current_state = initial_state
		current_state.enter()
		state_changed.emit(current_state.name)


func handle_input(event: InputEvent) -> void:
	if current_state != null:
		current_state.handle_input(event)


func process(delta: float) -> void:
	if current_state != null:
		current_state.process(delta)


func physics_process(delta: float) -> void:
	if current_state != null:
		current_state.physics_process(delta)


func transition_to(state_name: StringName) -> void:
	var next_state: PlayerState = get_node_or_null(NodePath(state_name)) as PlayerState
	if next_state == null or next_state == current_state:
		return
	var exiting_name: StringName = current_state.name if current_state != null else &""
	previous_state_name = exiting_name
	if exiting_name == &"Walking" and state_name != &"Walking":
		var owner_player: Player = get_parent() as Player
		if owner_player != null and owner_player.tether_cable != null:
			var crank: WinchCrankController = owner_player.tether_cable.get_crank_controller()
			if crank != null and crank.is_active():
				crank.cancel_crank(&"state_changed")
	if current_state != null:
		current_state.exit()
	current_state = next_state
	current_state.enter()
	state_changed.emit(current_state.name)
	substate_changed.emit()


func get_main_state() -> MainState:
	if current_state == null:
		return MainState.WALKING
	match current_state.name:
		&"Piloting":
			return MainState.PILOTING
		&"SwimFree", &"SwimLinked":
			return MainState.SWIMMING
		&"ClimbingLadder":
			return MainState.CLIMBING_LADDER
		_:
			return MainState.WALKING


func is_swimming() -> bool:
	return get_main_state() == MainState.SWIMMING


func is_climbing_ladder() -> bool:
	return get_main_state() == MainState.CLIMBING_LADDER


func set_sprinting(value: bool) -> void:
	if is_sprinting != value:
		is_sprinting = value
		substate_changed.emit()


func toggle_tether_attached() -> bool:
	has_tether_attached = not has_tether_attached
	substate_changed.emit()
	return has_tether_attached


func enter_water() -> void:
	var owner_player: Player = get_parent() as Player
	var heavy_busy: bool = (
		owner_player != null
		and owner_player.tether_cable != null
		and owner_player.tether_cable.is_attached_to_heavy_target()
	)
	var use_linked: bool = has_tether_attached and not heavy_busy
	has_tether_attached = false
	is_linked = use_linked
	if use_linked:
		transition_to(&"SwimLinked")
	else:
		transition_to(&"SwimFree")


func exit_water_to_walking() -> void:
	is_linked = false
	has_tether_attached = false
	transition_to(&"Walking")


func start_ladder_climb() -> void:
	is_linked = false
	has_tether_attached = false
	if get_node_or_null(NodePath("ClimbingLadder")) != null:
		transition_to(&"ClimbingLadder")
	else:
		exit_water_to_walking()


func transfer_tether_to_heavy_target(target: RescueTarget) -> bool:
	if current_state == null or current_state.name != &"SwimLinked" or not is_linked:
		return false
	if target == null or not is_instance_valid(target) or not target.can_attach_tether():
		return false
	var owner_player: Player = get_parent() as Player
	if owner_player == null or owner_player.tether_cable == null:
		return false
	if not owner_player.tether_cable.transfer_to_heavy_target(target):
		return false

	is_linked = false
	has_tether_attached = false
	transition_to(&"SwimFree")
	tether_transferred_to_target.emit(target)
	return true


func cut_tether() -> void:
	var changed: bool = false
	var owner_player: Player = get_parent() as Player
	if owner_player != null and owner_player.tether_cable != null:
		owner_player.tether_cable.cancel_emergency_pull(&"cable_cut")
		owner_player.tether_cable.notify_cable_cut()

	if current_state != null and current_state.name == &"SwimLinked":
		is_linked = false
		has_tether_attached = false
		transition_to(&"SwimFree")
		changed = true

	if owner_player != null and owner_player.tether_cable != null:
		if owner_player.tether_cable.is_attached_to_heavy_target() or owner_player.tether_cable.is_linked:
			owner_player.tether_cable.force_release_all(&"cable_cut")
			changed = true

	if changed:
		substate_changed.emit()


func toggle_pilot_camera_mode() -> PilotCameraMode:
	if last_pilot_camera_mode == PilotCameraMode.CABIN_FP:
		last_pilot_camera_mode = PilotCameraMode.EXTERNAL_TP
	else:
		last_pilot_camera_mode = PilotCameraMode.CABIN_FP
	substate_changed.emit()
	return last_pilot_camera_mode
