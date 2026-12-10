extends RigidBody3D

enum DriftState {
	INACTIVE,
	MOVING,
	WAITING,
}

@export var ocean: Node3D
@export var seabed: Node3D
@export var core_boundary: Node3D
@export var buoyancy_strength: float = 3400.0
@export var max_submersion_depth: float = 1.6
@export var submersion_smooth_depth: float = 0.45
@export var water_vertical_damping: float = 840.0
@export var wave_velocity_coupling: float = 0.75

@export var engine_forward_force: float = 6800.0
@export var engine_reverse_force: float = 3400.0
@export var turn_torque: float = 3400.0
@export var turn_bank_torque: float = 420.0
@export var throttle_accel_rate: float = 4.0
@export var throttle_release_rate: float = 5.5
@export var steer_response_rate: float = 5.5

@export var forward_drag: float = 500.0
@export var forward_quad_drag: float = 48.0
@export var lateral_drag: float = 2400.0
@export var pitch_water_damping: float = 1100.0
@export var roll_water_damping: float = 550.0
@export var yaw_water_damping: float = 2400.0
@export var upright_torque_strength: float = 2200.0
@export var sea_current: Vector2 = Vector2(0.35, 0.15)
@export var controls_enabled: bool = true

@export_group("Exponential Speed Progression")
@export var max_forward_speed: float = 19.0
@export var min_cruise_speed: float = 3.8
@export var max_reverse_speed: float = 7.5
@export var accel_ramp_duration: float = 4.2
@export var accel_ramp_decay: float = 1.6
@export var accel_exponent: float = 3.0
@export var speed_servo_gain: float = 680.0

@export_group("Emergency Drift")
@export var emergency_max_radius: float = 68.0
@export var emergency_min_leg_distance: float = 22.0
@export var emergency_cruise_throttle: float = 0.42
@export var emergency_wait_min: float = 7.0
@export var emergency_wait_max: float = 10.0
@export var emergency_max_leg_time: float = 14.0
@export var emergency_arrival_radius: float = 6.5

var _buoyancy_points: Array[Marker3D] = []
var _smoothed_throttle: float = 0.0
var _smoothed_steer: float = 0.0
var _speed_ramp: float = 0.0
var _current_forward_speed: float = 0.0
var _speed_ratio: float = 0.0

var _drift_state: DriftState = DriftState.INACTIVE
var _drift_origin: Vector3 = Vector3.ZERO
var _drift_waypoint: Vector3 = Vector3.ZERO
var _drift_timer: float = 0.0
var _drift_rng := RandomNumberGenerator.new()
var _cue_time: float = 0.0

var _emergency_light: OmniLight3D
var _mast_beacon: MeshInstance3D
var _engine_audio: AudioStreamPlayer3D
var _wake_bubbles: GPUParticles3D
var _deck_water: Node3D


func _ready() -> void:
	_drift_rng.randomize()
	if ocean == null:
		ocean = get_node_or_null("../Ocean") as Node3D
	if seabed == null:
		seabed = get_node_or_null("../Seabed") as Node3D
	if core_boundary == null:
		core_boundary = get_node_or_null("../CoreBoundary") as Node3D

	var points_root: Node = get_node_or_null("BuoyancyPoints")
	if points_root != null:
		for child in points_root.get_children():
			if child is Marker3D:
				_buoyancy_points.append(child as Marker3D)

	_emergency_light = get_node_or_null("EmergencyLight") as OmniLight3D
	_mast_beacon = get_node_or_null("MastBeacon") as MeshInstance3D
	_engine_audio = get_node_or_null("EngineAudio") as AudioStreamPlayer3D
	_wake_bubbles = get_node_or_null("WakeBubbles") as GPUParticles3D
	_deck_water = get_node_or_null("DeckWaterSystem") as Node3D

	if _engine_audio != null and _engine_audio.stream == null:
		_engine_audio.stream = ProceduralSFX.create_engine_loop()
	if _emergency_light != null:
		_emergency_light.light_energy = 1.2
	if _wake_bubbles != null:
		_wake_bubbles.emitting = false


func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled


func start_emergency_drift(anchor_origin: Vector3) -> void:
	_drift_origin = Vector3(anchor_origin.x, 0.0, anchor_origin.z)
	_drift_state = DriftState.MOVING
	_pick_next_drift_waypoint()
	_drift_timer = emergency_max_leg_time


func stop_emergency_drift() -> void:
	_drift_state = DriftState.INACTIVE
	_drift_timer = 0.0
	if _emergency_light != null:
		_emergency_light.light_energy = 1.2


func is_emergency_drifting() -> bool:
	return _drift_state != DriftState.INACTIVE


func get_drift_state() -> DriftState:
	return _drift_state


func get_forward_speed() -> float:
	return _current_forward_speed


func get_speed_ratio() -> float:
	return _speed_ratio


func reset_speed_ramp() -> void:
	_speed_ramp = 0.0


func get_deck_water_system() -> Node3D:
	return _deck_water


func get_deck_water_level() -> float:
	if _deck_water != null and _deck_water.has_method("get_water_level"):
		return float(_deck_water.get_water_level())
	return 0.0


func apply_subtle_predator_nudge(direction_xz: Vector3, strength: float = 1.0) -> void:
	var dir_xz := Vector3(direction_xz.x, 0.0, direction_xz.z)
	if dir_xz.length_squared() < 0.001:
		dir_xz = Vector3(1.0, 0.0, 0.0)
	else:
		dir_xz = dir_xz.normalized()

	var clamped_strength: float = clampf(strength, 0.25, 1.5)
	var roll_sign: float = 1.0 if dir_xz.dot(global_basis.x) >= 0.0 else -1.0
	apply_central_impulse(dir_xz * (420.0 * clamped_strength))
	apply_torque_impulse(global_basis.z * (roll_sign * 520.0 * clamped_strength))
	apply_torque_impulse(Vector3.UP * (-roll_sign * 280.0 * clamped_strength))


func _physics_process(delta: float) -> void:
	if ocean == null or _buoyancy_points.is_empty():
		return

	var has_wave_state: bool = ocean.has_method("get_wave_state")
	if not has_wave_state and not ocean.has_method("get_wave_height"):
		return

	var com_world: Vector3 = to_global(center_of_mass) if center_of_mass_mode == CENTER_OF_MASS_MODE_CUSTOM else global_position
	var submerged_sum: float = 0.0

	for probe in _buoyancy_points:
		var probe_pos: Vector3 = probe.global_position
		var wave_y: float
		var wave_vy: float = 0.0
		if has_wave_state:
			var wave_state: Vector2 = ocean.get_wave_state(probe_pos.x, probe_pos.z)
			wave_y = wave_state.x
			wave_vy = wave_state.y
		else:
			wave_y = ocean.get_wave_height(probe_pos.x, probe_pos.z)

		var depth: float = wave_y - probe_pos.y
		if depth > 0.0:
			submerged_sum += clampf(depth / submersion_smooth_depth, 0.0, 1.0)
			var effective_depth: float = minf(depth, max_submersion_depth)
			var point_vel: Vector3 = linear_velocity + angular_velocity.cross(probe_pos - com_world)
			var rel_vy: float = point_vel.y - wave_vy * wave_velocity_coupling
			var damp_factor: float = clampf(depth / 0.35, 0.0, 1.0)
			var vertical_force: float = buoyancy_strength * effective_depth - rel_vy * water_vertical_damping * damp_factor
			apply_force(Vector3.UP * vertical_force, probe_pos - global_position)

	var submerged_factor: float = submerged_sum / float(_buoyancy_points.size())

	var flat_forward: Vector3 = -global_basis.z
	flat_forward.y = 0.0
	if flat_forward.length_squared() > 0.0001:
		flat_forward = flat_forward.normalized()
	else:
		flat_forward = Vector3.FORWARD

	var flat_right: Vector3 = global_basis.x
	flat_right.y = 0.0
	if flat_right.length_squared() > 0.0001:
		flat_right = flat_right.normalized()
	else:
		flat_right = Vector3.RIGHT

	var raw_throttle: float = 0.0
	var raw_steer: float = 0.0
	if controls_enabled:
		raw_throttle = Input.get_axis("move_backward", "move_forward")
		raw_steer = Input.get_axis("move_right", "move_left")
	elif _drift_state != DriftState.INACTIVE:
		var ai_cmd: Vector2 = _update_emergency_drift_ai(delta, flat_forward, flat_right)
		raw_throttle = ai_cmd.x
		raw_steer = ai_cmd.y

	var throttle_rate: float = throttle_accel_rate if absf(raw_throttle) > absf(_smoothed_throttle) else throttle_release_rate
	_smoothed_throttle = lerpf(_smoothed_throttle, raw_throttle, 1.0 - exp(-throttle_rate * delta))
	_smoothed_steer = lerpf(_smoothed_steer, raw_steer, 1.0 - exp(-steer_response_rate * delta))

	if submerged_factor > 0.0:
		var current_vel := Vector3(sea_current.x, 0.0, sea_current.y)
		var rel_vel: Vector3 = linear_velocity - current_vel
		var fwd_speed: float = rel_vel.dot(flat_forward)
		var lat_speed: float = rel_vel.dot(flat_right)
		var drag_mult: float = float(_deck_water.get_drag_multiplier()) if (_deck_water != null and _deck_water.has_method("get_drag_multiplier")) else 1.0
		var drag: Vector3 = (
			-flat_forward * (fwd_speed * forward_drag + fwd_speed * absf(fwd_speed) * forward_quad_drag) * drag_mult
			- flat_right * (lat_speed * lateral_drag)
		)
		apply_central_force(drag * submerged_factor)

		# Local-space angular water damping (X = pitch, Y = yaw, Z = roll)
		var local_ang_vel: Vector3 = global_basis.inverse() * angular_velocity
		var local_damp_torque := Vector3(
			-local_ang_vel.x * pitch_water_damping,
			-local_ang_vel.y * yaw_water_damping,
			-local_ang_vel.z * roll_water_damping
		)
		apply_torque((global_basis * local_damp_torque) * submerged_factor)

		if controls_enabled and raw_throttle > 0.05:
			_speed_ramp = clampf(_speed_ramp + (delta / maxf(accel_ramp_duration, 0.2)) * raw_throttle, 0.0, 1.0)
		else:
			_speed_ramp = maxf(0.0, _speed_ramp - delta * accel_ramp_decay)

		if controls_enabled and _smoothed_throttle > 0.005:
			var exp_k: float = maxf(accel_exponent, 0.05)
			var exp_progress: float = (exp(exp_k * _speed_ramp) - 1.0) / (exp(exp_k) - 1.0)
			var desired_fwd_speed: float = lerpf(min_cruise_speed, max_forward_speed, exp_progress) * _smoothed_throttle
			var drag_eq: float = desired_fwd_speed * forward_drag + desired_fwd_speed * desired_fwd_speed * forward_quad_drag
			var servo: float = clampf((desired_fwd_speed - fwd_speed) * speed_servo_gain, -6000.0, 11000.0)
			var thrust: float = maxf(0.0, drag_eq + servo)
			apply_central_force(flat_forward * thrust * submerged_factor)
			if fwd_speed > max_forward_speed:
				apply_central_force(-flat_forward * ((fwd_speed - max_forward_speed) * 1400.0 * submerged_factor))
		elif absf(_smoothed_throttle) > 0.005:
			if controls_enabled and _smoothed_throttle < 0.0 and fwd_speed < -max_reverse_speed:
				apply_central_force(flat_forward * ((-max_reverse_speed - fwd_speed) * 1000.0 * submerged_factor))
			else:
				var thrust: float = _smoothed_throttle * (engine_forward_force if _smoothed_throttle > 0.0 else engine_reverse_force)
				apply_central_force(flat_forward * thrust * submerged_factor)

		_current_forward_speed = maxf(0.0, fwd_speed)
		_speed_ratio = clampf(_current_forward_speed / maxf(max_forward_speed, 0.1), 0.0, 1.0)

		if absf(_smoothed_steer) > 0.005:
			apply_torque(Vector3.UP * _smoothed_steer * turn_torque * submerged_factor)
			var steer_speed_ratio: float = clampf(fwd_speed / 6.0, -0.5, 1.0)
			apply_torque(global_basis.z * (_smoothed_steer * steer_speed_ratio * turn_bank_torque * submerged_factor))
	else:
		_speed_ramp = maxf(0.0, _speed_ramp - delta * accel_ramp_decay)
		_current_forward_speed = lerpf(_current_forward_speed, 0.0, 1.0 - exp(-4.0 * delta))
		_speed_ratio = clampf(_current_forward_speed / maxf(max_forward_speed, 0.1), 0.0, 1.0)

	var righting_axis: Vector3 = global_basis.y.cross(Vector3.UP)
	apply_torque(righting_axis * upright_torque_strength)

	if _deck_water != null:
		if _deck_water.has_method("get_water_weight_force") and _deck_water.has_method("get_water_weight_local_offset"):
			var weight_force: float = float(_deck_water.get_water_weight_force())
			if weight_force > 1.0:
				var drift_scale: float = 0.35 if is_emergency_drifting() else 1.0
				var local_off: Vector3 = _deck_water.get_water_weight_local_offset()
				apply_force(Vector3.DOWN * (weight_force * drift_scale), global_basis * local_off)
		if controls_enabled and _deck_water.has_method("consume_wave_impact_impulse"):
			var imp: Dictionary = _deck_water.consume_wave_impact_impulse()
			var lin_imp: Vector3 = imp.get("linear", Vector3.ZERO) as Vector3
			var tor_imp: Vector3 = imp.get("torque", Vector3.ZERO) as Vector3
			if lin_imp.length_squared() > 0.0001:
				apply_central_impulse(lin_imp)
			if tor_imp.length_squared() > 0.0001:
				apply_torque_impulse(tor_imp)

	_update_world_cues(delta)


func _update_emergency_drift_ai(delta: float, flat_forward: Vector3, flat_right: Vector3) -> Vector2:
	_drift_timer -= delta

	var pos_xz := Vector3(global_position.x, 0.0, global_position.z)
	if pos_xz.distance_to(_drift_origin) > emergency_max_radius:
		_drift_waypoint = _drift_origin
		_drift_state = DriftState.MOVING
		_drift_timer = emergency_max_leg_time

	if _drift_state == DriftState.WAITING:
		if _drift_timer <= 0.0:
			_pick_next_drift_waypoint()
			_drift_state = DriftState.MOVING
			_drift_timer = emergency_max_leg_time
		return Vector2.ZERO

	# DriftState.MOVING: navigate to _drift_waypoint, then pause in WAITING window
	var to_wp: Vector3 = _drift_waypoint - pos_xz
	var dist_to_wp: float = to_wp.length()
	if dist_to_wp <= emergency_arrival_radius or _drift_timer <= 0.0:
		_drift_state = DriftState.WAITING
		_drift_timer = _drift_rng.randf_range(emergency_wait_min, emergency_wait_max)
		return Vector2.ZERO

	var dir: Vector3 = to_wp / maxf(dist_to_wp, 0.001)
	var fwd_dot: float = dir.dot(flat_forward)
	var right_dot: float = dir.dot(flat_right)

	var steer_cmd: float
	if fwd_dot < 0.0:
		steer_cmd = -1.0 if right_dot >= 0.0 else 1.0
	else:
		steer_cmd = clampf(-right_dot * 2.2, -1.0, 1.0)

	var throttle_cmd: float = emergency_cruise_throttle if fwd_dot > 0.15 else (emergency_cruise_throttle * 0.4)
	return Vector2(throttle_cmd, steer_cmd)


func _pick_next_drift_waypoint() -> void:
	var pos_xz := Vector3(global_position.x, 0.0, global_position.z)
	var safe_radius: float = maxf(emergency_max_radius * 0.88, emergency_min_leg_distance + 2.0)

	for _attempt in range(24):
		var angle: float = _drift_rng.randf_range(0.0, TAU)
		var r: float = _drift_rng.randf_range(emergency_min_leg_distance, safe_radius)
		var cand := _drift_origin + Vector3(cos(angle) * r, 0.0, sin(angle) * r)
		if cand.distance_to(pos_xz) < emergency_min_leg_distance * 0.75:
			continue
		if seabed != null and seabed.has_method("get_height_at"):
			if float(seabed.get_height_at(cand.x, cand.z)) > -4.5:
				continue
		if core_boundary != null and core_boundary.has_method("is_point_inside"):
			if core_boundary.is_point_inside(cand, 4.0) != true:
				continue
		_drift_waypoint = cand
		return

	_drift_waypoint = _drift_origin


func _update_world_cues(delta: float) -> void:
	_cue_time += delta
	var in_emergency: bool = _drift_state != DriftState.INACTIVE

	if _emergency_light != null:
		if in_emergency:
			var pulse: float = 0.5 + 0.5 * sin(_cue_time * 5.2)
			_emergency_light.light_energy = lerpf(4.2, 7.8, pulse)
		else:
			_emergency_light.light_energy = 1.2

	if _mast_beacon != null:
		var mat := _mast_beacon.get_active_material(0) as StandardMaterial3D
		if mat != null:
			if in_emergency:
				var pulse: float = 0.5 + 0.5 * sin(_cue_time * 5.2)
				mat.emission_energy_multiplier = lerpf(1.8, 4.0, pulse)
			else:
				mat.emission_energy_multiplier = 1.0

	if _engine_audio != null and _engine_audio.stream != null:
		var should_play: bool = in_emergency or (controls_enabled and absf(_smoothed_throttle) > 0.06)
		if should_play:
			if not _engine_audio.playing:
				_engine_audio.play()
			if _drift_state == DriftState.WAITING:
				_engine_audio.pitch_scale = 0.72
				_engine_audio.volume_db = -10.5
			elif _drift_state == DriftState.MOVING:
				_engine_audio.pitch_scale = 1.15
				_engine_audio.volume_db = -3.5
			else:
				var drive_intensity: float = maxf(absf(_smoothed_throttle), _speed_ratio)
				_engine_audio.pitch_scale = lerpf(0.8, 1.55, clampf(drive_intensity, 0.0, 1.0))
				_engine_audio.volume_db = lerpf(-14.0, -4.0, clampf(drive_intensity, 0.0, 1.0))
		elif _engine_audio.playing:
			_engine_audio.stop()

	if _wake_bubbles != null:
		_wake_bubbles.emitting = in_emergency or (controls_enabled and absf(_smoothed_throttle) > 0.1)
