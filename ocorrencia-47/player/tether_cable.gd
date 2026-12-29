class_name TetherCable
extends Node3D
## Fachada no Player para o carretel elástico (TetherReel) montado no barco.

signal rope_snapped(target: RescueTarget, raw_distance: float, max_length_at_snap: float)

@export var is_linked: bool = false
@export var max_length: float = 25.0
@export var slack_length: float = 12.5
@export var elastic_stiffness: float = 10.0

var _tether_reel: TetherReel = null
var _attach_target: Node3D = null


func _ready() -> void:
	# Roda após Boat (-10), TetherReel (-5) e Player (0).
	process_physics_priority = 1


func set_tether_reel(reel: TetherReel) -> void:
	_tether_reel = reel
	if _tether_reel != null and is_instance_valid(_tether_reel):
		_connect_reel_signals(_tether_reel)
		max_length = _tether_reel.max_length
		slack_length = _tether_reel.get_rest_length()
		if _attach_target != null:
			_tether_reel.set_player_attach_target(_attach_target)
		if not _tether_reel.is_attached_to_heavy_target():
			_tether_reel.set_linked(is_linked)


func _connect_reel_signals(reel: TetherReel) -> void:
	if reel == null or not is_instance_valid(reel):
		return
	if not reel.heavy_target_detached.is_connected(_on_reel_heavy_target_detached):
		reel.heavy_target_detached.connect(_on_reel_heavy_target_detached)
	if reel.has_signal(&"rope_snapped") and not reel.rope_snapped.is_connected(_on_reel_rope_snapped):
		reel.rope_snapped.connect(_on_reel_rope_snapped)


func _on_reel_heavy_target_detached(_target: RescueTarget, _reason: StringName) -> void:
	is_linked = false
	var owner_player: Player = get_parent() as Player
	if owner_player != null and owner_player.state_machine != null:
		owner_player.state_machine.substate_changed.emit()


func _on_reel_rope_snapped(target: RescueTarget, raw_distance: float, max_length_at_snap: float) -> void:
	rope_snapped.emit(target, raw_distance, max_length_at_snap)


func set_attach_target(target_node: Node3D) -> void:
	_attach_target = target_node
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		reel.set_player_attach_target(target_node)


func step_rope(player_attach_position: Vector3, delta: float) -> void:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null and not reel.is_attached_to_heavy_target():
		reel.step_rope_simulation(player_attach_position, delta)


func _resolve_tether_reel() -> TetherReel:
	if _tether_reel != null and not is_instance_valid(_tether_reel):
		_tether_reel = null
	if _tether_reel == null and is_inside_tree():
		var boat_node: Boat = get_tree().get_first_node_in_group(&"boat") as Boat
		if boat_node != null:
			_tether_reel = boat_node.get_tether_reel()
			if _tether_reel != null and is_instance_valid(_tether_reel):
				_connect_reel_signals(_tether_reel)
				max_length = _tether_reel.max_length
				slack_length = _tether_reel.get_rest_length()
				if _attach_target != null:
					_tether_reel.set_player_attach_target(_attach_target)
				if not _tether_reel.is_attached_to_heavy_target():
					_tether_reel.set_linked(is_linked)
	return _tether_reel


func set_linked(linked: bool) -> void:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null and reel.is_attached_to_heavy_target():
		is_linked = false
		return
	is_linked = linked
	if reel != null:
		reel.set_linked(linked)


func transfer_to_heavy_target(target: RescueTarget) -> bool:
	var reel: TetherReel = _resolve_tether_reel()
	if reel == null or target == null or not is_instance_valid(target):
		return false
	if reel.attach_to_heavy_target(target):
		is_linked = false
		return true
	return false


func start_heavy_winch() -> bool:
	var reel: TetherReel = _resolve_tether_reel()
	if reel == null:
		return false
	return reel.start_heavy_winch()


func force_release_all(reason: StringName = &"reset") -> void:
	is_linked = false
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		reel.force_release_all(reason)


func is_attached_to_heavy_target() -> bool:
	var reel: TetherReel = _resolve_tether_reel()
	return reel != null and reel.is_attached_to_heavy_target()


func is_winching_heavy_target() -> bool:
	var reel: TetherReel = _resolve_tether_reel()
	return reel != null and reel.is_winching_heavy()


func get_attached_heavy_target() -> RescueTarget:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.get_attached_heavy_target()
	return null


func get_heavy_target_distance() -> float:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.get_heavy_target_distance()
	return 0.0


func apply_tether_constraint_full(
	player_position: Vector3,
	desired_velocity: Vector3,
	delta: float
) -> Dictionary:
	if not is_linked or is_attached_to_heavy_target():
		return {
			"velocity": desired_velocity,
			"clamped_position": player_position,
			"position_clamped": false,
		}
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.apply_elastic_constraint(player_position, desired_velocity, delta)
	return {
		"velocity": desired_velocity,
		"clamped_position": player_position,
		"position_clamped": false,
	}


func apply_tether_constraint(
	player_position: Vector3,
	anchor_position: Vector3,
	desired_velocity: Vector3,
	delta: float
) -> Vector3:
	if not is_linked or is_attached_to_heavy_target():
		return desired_velocity

	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		var result: Dictionary = reel.apply_elastic_constraint(player_position, desired_velocity, delta)
		return result["velocity"] as Vector3

	var to_player: Vector3 = player_position - anchor_position
	var dist: float = to_player.length()
	if dist <= slack_length or dist <= 0.001:
		return desired_velocity

	var radial_dir: Vector3 = to_player / dist
	var out_speed: float = desired_velocity.dot(radial_dir)
	var result_vel: Vector3 = desired_velocity

	if dist >= max_length:
		if out_speed > 0.0:
			result_vel -= radial_dir * out_speed
		var overshoot: float = dist - max_length
		result_vel -= radial_dir * minf(overshoot * elastic_stiffness + 0.5, 4.0)
	else:
		var ratio: float = (dist - slack_length) / maxf(max_length - slack_length, 0.1)
		if out_speed > 0.0:
			result_vel -= radial_dir * (out_speed * ratio * 0.72)

	return result_vel


func update_visual(_anchor_position: Vector3, player_attach_position: Vector3) -> void:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null and not reel.is_attached_to_heavy_target():
		reel.update_rope_visual(player_attach_position)


func get_tether_reel() -> TetherReel:
	return _resolve_tether_reel()


func get_motor_controller() -> WinchMotorController:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.get_motor_controller()
	return null


func get_crank_controller() -> WinchCrankController:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.get_crank_controller()
	return null


func is_crank_minigame_active() -> bool:
	var crank: WinchCrankController = get_crank_controller()
	return crank != null and crank.is_active()


func cancel_emergency_pull(reason: StringName = &"cancelled") -> void:
	var motor: WinchMotorController = get_motor_controller()
	if motor != null and motor.is_emergency_pulling:
		motor.cancel_emergency_pull(reason)


func set_cut_tell_state(tell_state: int) -> void:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		reel.set_cut_tell_state(tell_state as TetherReel.CutTellState)


func notify_cable_cut() -> void:
	var motor: WinchMotorController = get_motor_controller()
	if motor != null and motor.is_emergency_pulling:
		motor.cancel_emergency_pull(&"cable_cut")
	var crank: WinchCrankController = get_crank_controller()
	if crank != null:
		crank.notify_cable_cut()
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		reel.notify_cable_cut()


func reset_winch_motor() -> void:
	var motor: WinchMotorController = get_motor_controller()
	if motor != null:
		motor.reset_motor_state()
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		reel.reset_cable_cut()


func get_stretch_ratio() -> float:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.get_stretch_ratio()
	return 0.0


func get_tension_ratio() -> float:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.tension_ratio
	return 0.0


func get_paid_out_length() -> float:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.get_paid_out_length()
	return 0.0


func get_current_span() -> float:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.get_current_span()
	return 0.0


func get_rest_length() -> float:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.get_rest_length()
	return slack_length


func get_max_stretch() -> float:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.get_max_stretch()
	return maxf(max_length - slack_length, 0.0)


func get_current_length() -> float:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.current_length
	return 0.0


func get_tension_factor() -> float:
	if not is_linked or is_attached_to_heavy_target():
		return 0.0
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.get_tension_factor()
	return 0.0


func get_dredge_state_name() -> String:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null and reel.has_method(&"get_dredge_state_name"):
		return reel.get_dredge_state_name()
	return "IDLE"


func get_line_visual_state_name() -> String:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null and reel.has_method(&"get_line_visual_state_name"):
		return reel.get_line_visual_state_name()
	return "SLACK"


func get_dredge_tension() -> float:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null and reel.has_method(&"get_dredge_tension"):
		return reel.get_dredge_tension()
	return 0.0


func get_line_speed() -> float:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null and reel.has_method(&"get_line_speed"):
		return reel.get_line_speed()
	return 0.0


func get_dredge_debug_snapshot() -> Dictionary:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null and reel.has_method(&"get_debug_snapshot"):
		return reel.get_debug_snapshot()
	return {
		"dredge_state": "IDLE",
		"line_state": "SLACK",
		"current_length": 0.0,
		"paid_out_length": 0.0,
		"current_span": 0.0,
		"rest_length": slack_length,
		"max_stretch": maxf(max_length - slack_length, 0.0),
		"max_length": max_length,
		"tension": 0.0,
		"resistance": 0.0,
		"line_speed": 0.0,
		"remaining_turns": 0.0,
		"active_layers": 0,
	}


func get_rope_color() -> Color:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.get_rope_color()
	return Color(0.74, 0.72, 0.65, 1.0)


func get_fairlead_global_position() -> Vector3:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null and reel.has_method(&"get_fairlead_global_position"):
		return reel.get_fairlead_global_position()
	return global_position


func clamp_player_attach_position(attach_pos: Vector3) -> Vector3:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null and reel.has_method(&"clamp_player_attach_position"):
		return reel.clamp_player_attach_position(attach_pos)
	return attach_pos


func get_max_length() -> float:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.max_length
	return max_length


func set_max_length(new_max: float) -> void:
	max_length = clampf(new_max, 10.0, 120.0)
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null and reel.has_method(&"set_max_length"):
		reel.set_max_length(max_length)
		slack_length = reel.get_rest_length()
	else:
		slack_length = max_length * 0.5
