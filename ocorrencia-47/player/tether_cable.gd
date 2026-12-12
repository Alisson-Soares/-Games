class_name TetherCable
extends Node3D
## Fachada no Player para o carretel elástico (TetherReel) montado no barco.

@export var is_linked: bool = false
@export var max_length: float = 25.0
@export var slack_length: float = 12.5
@export var elastic_stiffness: float = 10.0

var _tether_reel: TetherReel = null
var _attach_target: Node3D = null


func set_tether_reel(reel: TetherReel) -> void:
	_tether_reel = reel
	if _tether_reel != null:
		_tether_reel.set_linked(is_linked)
		if _attach_target != null:
			_tether_reel.set_attach_target(_attach_target)


func set_attach_target(target_node: Node3D) -> void:
	_attach_target = target_node
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		reel.set_attach_target(target_node)


func step_rope(player_attach_position: Vector3, delta: float) -> void:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		reel.step_rope_simulation(player_attach_position, delta)


func _resolve_tether_reel() -> TetherReel:
	if _tether_reel == null and is_inside_tree():
		var boat_node: Boat = get_tree().get_first_node_in_group(&"boat") as Boat
		if boat_node != null:
			_tether_reel = boat_node.get_tether_reel()
			if _tether_reel != null:
				_tether_reel.set_linked(is_linked)
				if _attach_target != null:
					_tether_reel.set_attach_target(_attach_target)
	return _tether_reel


func set_linked(linked: bool) -> void:
	is_linked = linked
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		reel.set_linked(linked)


func apply_tether_constraint_full(
	player_position: Vector3,
	desired_velocity: Vector3,
	delta: float
) -> Dictionary:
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
	if not is_linked:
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
	if reel != null:
		reel.update_rope_visual(player_attach_position)


func get_stretch_ratio() -> float:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.get_stretch_ratio()
	return 0.0


func get_current_length() -> float:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.current_length
	return 0.0


func get_tension_factor() -> float:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.get_tension_factor()
	return 0.0


func get_rope_color() -> Color:
	var reel: TetherReel = _resolve_tether_reel()
	if reel != null:
		return reel.get_rope_color()
	return Color(0.74, 0.72, 0.65, 1.0)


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
