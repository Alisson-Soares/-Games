class_name StateClimbingLadder
extends PlayerState
## Fluxo contínuo de escalada da escada do barco em espaço local (sem teleporte).

enum Phase {
	ALIGNING = 0,
	CLIMBING = 1,
}

@export var align_duration: float = 0.16
@export var climb_duration: float = 1.85
@export_range(0.4, 0.9, 0.01) var vertical_phase_ratio: float = 0.76
@export var step_over_arc_height: float = 0.24
@export var yaw_align_speed: float = 14.0

var _phase: Phase = Phase.ALIGNING
var _elapsed: float = 0.0
var _start_local: Vector3 = Vector3.ZERO
var _bottom_local: Vector3 = Vector3.ZERO
var _rail_top_local: Vector3 = Vector3.ZERO
var _crest_local: Vector3 = Vector3.ZERO
var _deck_exit_local: Vector3 = Vector3.ZERO
var _inward_local_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
var _saved_col_disabled: bool = false


func enter() -> void:
	if state_machine != null:
		state_machine.is_linked = false
		state_machine.has_tether_attached = false
		state_machine.set_sprinting(false)

	if player == null:
		return

	if player.tether_cable != null and not player.tether_cable.is_attached_to_heavy_target():
		player.tether_cable.set_linked(false)

	player.velocity = Vector3.ZERO
	player.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	player.set_swim_collision_profile(false)
	if player.collision_shape != null:
		_saved_col_disabled = player.collision_shape.disabled
		player.collision_shape.disabled = true

	if player.boat == null:
		if state_machine != null:
			state_machine.transition_to(&"Walking")
		return

	var anchors: Dictionary = player.boat.get_ladder_climb_anchors_local()
	_bottom_local = anchors["bottom_local"] as Vector3
	_rail_top_local = anchors["rail_top_local"] as Vector3
	_deck_exit_local = anchors["deck_exit_local"] as Vector3
	_crest_local = anchors.get("crest_local", _rail_top_local.lerp(_deck_exit_local, 0.5) + Vector3(0.0, 0.08, 0.0)) as Vector3
	_inward_local_dir = (anchors.get("inward_local_dir", Vector3(0.0, 0.0, -1.0)) as Vector3).normalized()
	_start_local = player.boat.to_local(player.global_position)

	_phase = Phase.ALIGNING
	_elapsed = 0.0


func exit() -> void:
	if player != null:
		if player.collision_shape != null:
			player.collision_shape.disabled = _saved_col_disabled
		if player.visual_controller != null:
			player.visual_controller.stop_climb_ladder()


func physics_process(delta: float) -> void:
	if player == null or state_machine == null:
		return
	if player.boat == null:
		state_machine.transition_to(&"Walking")
		return

	player.velocity = Vector3.ZERO

	# Acompanha guinada do barco sem derivar o olhar.
	if player.camera_rig != null:
		var delta_yaw: float = player.boat.get_last_frame_delta_yaw()
		if not is_zero_approx(delta_yaw):
			player.camera_rig.add_yaw_offset(delta_yaw)
		var world_inward: Vector3 = player.boat.global_transform.basis * _inward_local_dir
		world_inward.y = 0.0
		if world_inward.length_squared() > 0.0001:
			var target_yaw: float = atan2(-world_inward.x, -world_inward.z)
			var yaw_alpha: float = 1.0 - exp(-yaw_align_speed * delta)
			player.camera_rig.lerp_look_yaw_toward(target_yaw, yaw_alpha)

	_elapsed += delta
	if _phase == Phase.ALIGNING:
		var dur_align: float = maxf(align_duration, 0.05)
		var t_align: float = clampf(_elapsed / dur_align, 0.0, 1.0)
		var s: float = t_align * t_align * (3.0 - 2.0 * t_align)
		var cur_local: Vector3 = _start_local.lerp(_bottom_local, s)
		player.global_position = player.boat.to_global(cur_local)
		if t_align >= 1.0:
			_phase = Phase.CLIMBING
			_elapsed = 0.0
			if player.visual_controller != null:
				player.visual_controller.set_climb_ladder_progress(0.0)
		return

	var dur_climb: float = maxf(climb_duration, 0.25)
	var p: float = clampf(_elapsed / dur_climb, 0.0, 1.0)
	var cur_climb_local: Vector3 = _sample_climb_path_local(p)
	player.global_position = player.boat.to_global(cur_climb_local)

	if player.visual_controller != null:
		player.visual_controller.set_climb_ladder_progress(p)

	if p >= 1.0:
		player.global_position = player.boat.to_global(_deck_exit_local)
		player.velocity = Vector3.ZERO
		state_machine.transition_to(&"Walking")


func _sample_climb_path_local(p: float) -> Vector3:
	if p <= 0.68:
		var tv: float = clampf(p / 0.68, 0.0, 1.0)
		return _bottom_local.lerp(_rail_top_local, tv)
	if p <= 0.86:
		var ts: float = clampf((p - 0.68) / 0.18, 0.0, 1.0)
		var ss: float = ts * ts * (3.0 - 2.0 * ts)
		var pos_over: Vector3 = _rail_top_local.lerp(_crest_local, ss)
		pos_over.y += sin(ts * PI) * 0.08
		return pos_over
	var td: float = clampf((p - 0.86) / 0.14, 0.0, 1.0)
	var sd: float = td * td * (3.0 - 2.0 * td)
	return _crest_local.lerp(_deck_exit_local, sd)


func get_progress() -> float:
	if _phase == Phase.ALIGNING:
		return 0.0
	return clampf(_elapsed / maxf(climb_duration, 0.25), 0.0, 1.0)


func get_phase() -> Phase:
	return _phase
