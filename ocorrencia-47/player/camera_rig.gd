class_name CameraRig
extends Node3D
## Controle desacoplado de perspectivas: observa o estado do jogador e aplica o perfil adequado.

enum CameraProfile {
	WALK_FP,
	WALK_TP_FUTURE,
	PILOT_CABIN_FP,
	PILOT_BOAT_TP,
	SWIM_FP,
}

@export var mouse_sensitivity: float = 0.0022
@export var min_pitch_degrees: float = -80.0
@export var max_pitch_degrees: float = 80.0
@export var walk_eye_height: float = 1.68
@export var swim_eye_height: float = 1.10
@export var pilot_tp_distance: float = 16.5
@export var pilot_tp_height: float = 8.5
@export var min_height_above_water: float = 0.85
@export var swim_surface_min_clearance: float = 0.14

@export_group("Neck Camera Anchor")
@export var use_neck_camera_anchor: bool = true
@export var neck_follow_smoothness: float = 14.0
@export var neck_bob_damp_ratio: float = 0.35
@export var neck_eye_forward_offset: float = 0.12
@export var neck_eye_up_offset: float = 0.02
@export var swim_anchor_max_vertical_delta: float = 0.04

@onready var camera: Camera3D = $Camera3D as Camera3D

var _player: Player = null
var _look_yaw: float = 0.0
var _look_pitch: float = 0.0
var _pilot_orbit_yaw: float = 0.0
var _pilot_orbit_pitch: float = -0.35
var _current_profile: CameraProfile = CameraProfile.WALK_FP
var _last_applied_profile: CameraProfile = CameraProfile.WALK_FP
var _profile_initialized: bool = false


func _ready() -> void:
	_player = get_parent() as Player
	_look_yaw = deg_to_rad(90.0)


func handle_input(event: InputEvent) -> void:

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		if _current_profile == CameraProfile.PILOT_BOAT_TP:
			_pilot_orbit_yaw -= motion.relative.x * mouse_sensitivity
			_pilot_orbit_pitch = clampf(
				_pilot_orbit_pitch - motion.relative.y * mouse_sensitivity,
				deg_to_rad(-70.0),
				deg_to_rad(-5.0)
			)
		else:
			_look_yaw -= motion.relative.x * mouse_sensitivity
			_look_pitch = clampf(
				_look_pitch - motion.relative.y * mouse_sensitivity,
				deg_to_rad(min_pitch_degrees),
				deg_to_rad(max_pitch_degrees)
			)


func _process(delta: float) -> void:
	if _player == null or _player.state_machine == null or camera == null:
		return

	_current_profile = _resolve_profile()
	var profile_changed: bool = (not _profile_initialized) or (_current_profile != _last_applied_profile)
	match _current_profile:
		CameraProfile.WALK_FP, CameraProfile.WALK_TP_FUTURE:
			_apply_first_person(walk_eye_height, delta, false, profile_changed)
		CameraProfile.SWIM_FP:
			_apply_first_person(swim_eye_height, delta, true, profile_changed)
		CameraProfile.PILOT_CABIN_FP:
			_apply_pilot_cabin_fp()
		CameraProfile.PILOT_BOAT_TP:
			_apply_pilot_boat_tp(delta)
	_last_applied_profile = _current_profile
	_profile_initialized = true


func _resolve_profile() -> CameraProfile:
	var sm: PlayerStateMachine = _player.state_machine
	match sm.get_main_state():
		PlayerStateMachine.MainState.PILOTING:
			if sm.last_pilot_camera_mode == PlayerStateMachine.PilotCameraMode.EXTERNAL_TP:
				return CameraProfile.PILOT_BOAT_TP
			return CameraProfile.PILOT_CABIN_FP
		PlayerStateMachine.MainState.SWIMMING:
			return CameraProfile.SWIM_FP
		_:
			return CameraProfile.WALK_FP


func _apply_first_person(
	eye_height: float,
	delta: float = 0.0,
	is_swimming: bool = false,
	snap_position: bool = true
) -> void:
	var target_pos: Vector3 = Vector3(0.0, eye_height, 0.0)
	if use_neck_camera_anchor and _player != null and _player.visual_controller != null:
		var vc: PlayerVisualController = _player.visual_controller
		var neck_pos: Vector3 = vc.get_neck_camera_local_position()
		var eye_offset: Vector3 = Basis(Vector3.UP, _look_yaw) * Vector3(0.0, neck_eye_up_offset, -neck_eye_forward_offset)
		if is_swimming:
			var swim_delta_y: float = clampf(
				neck_pos.y - swim_eye_height,
				-swim_anchor_max_vertical_delta,
				swim_anchor_max_vertical_delta
			)
			target_pos = Vector3(0.0, swim_eye_height + swim_delta_y, 0.0) + Vector3(eye_offset.x, 0.0, eye_offset.z)
		else:
			var rest_y: float = vc.get_neck_rest_height()
			var target_y: float = neck_pos.y if vc.is_climbing_ladder() else (rest_y + (neck_pos.y - rest_y) * neck_bob_damp_ratio)
			target_pos = Vector3(0.0, target_y, 0.0) + eye_offset

	if snap_position or delta <= 0.0:
		position = target_pos
	else:
		var alpha: float = 1.0 - exp(-neck_follow_smoothness * delta)
		position = position.lerp(target_pos, alpha)

	global_basis = Basis(Vector3.UP, _look_yaw) * Basis(Vector3.RIGHT, _look_pitch)
	if is_swimming and _player != null and _player.ocean != null:
		var water_at_player: float = _player.ocean.get_wave_height(_player.global_position)
		var surface_float_y: float = _player.ocean.get_player_surface_y(_player.global_position)
		var diving_down: bool = _player.is_action_held(&"swim_down") or _player.velocity.y < -0.65
		var in_surface_band: bool = (
			not diving_down
			and _player.global_position.y >= surface_float_y - 0.14
			and _player.global_position.y <= water_at_player + 0.35
		)
		if in_surface_band:
			var cam_world: Vector3 = global_position
			var fwd_xz := Vector3(-global_basis.z.x, 0.0, -global_basis.z.z)
			if fwd_xz.length_squared() > 0.0001:
				fwd_xz = fwd_xz.normalized()
			var wave_here: float = _player.ocean.get_wave_height(cam_world)
			var wave_ahead: float = _player.ocean.get_wave_height(cam_world + fwd_xz * 0.22)
			var min_cam_y: float = maxf(wave_here, wave_ahead) + swim_surface_min_clearance
			if cam_world.y < min_cam_y:
				position.y += (min_cam_y - cam_world.y)
	camera.position = Vector3.ZERO
	camera.rotation = Vector3.ZERO


func _apply_pilot_cabin_fp() -> void:
	position = Vector3(0.0, walk_eye_height, 0.0)
	global_basis = Basis(Vector3.UP, _look_yaw) * Basis(Vector3.RIGHT, _look_pitch)
	camera.position = Vector3.ZERO
	camera.rotation = Vector3.ZERO


func _apply_pilot_boat_tp(delta: float) -> void:
	if _player.boat == null:
		_apply_first_person(walk_eye_height)
		return

	var focus: Vector3 = _player.boat.get_camera_focus_global_position()
	var orbit_basis := Basis(Vector3.UP, _player.boat.rotation.y + _pilot_orbit_yaw) * Basis(Vector3.RIGHT, _pilot_orbit_pitch)
	var desired_pos: Vector3 = focus + orbit_basis * Vector3(0.0, 0.0, pilot_tp_distance) + Vector3(0.0, pilot_tp_height * 0.25, 0.0)

	var min_y: float = _get_ocean_height_at(desired_pos) + min_height_above_water
	if desired_pos.y < min_y:
		desired_pos.y = min_y

	var smooth_alpha: float = 1.0 - exp(-10.0 * delta)
	var lerped_pos: Vector3 = camera.global_position.lerp(desired_pos, smooth_alpha)
	var post_min_y: float = _get_ocean_height_at(lerped_pos) + min_height_above_water
	if lerped_pos.y < post_min_y:
		lerped_pos.y = post_min_y
	camera.global_position = lerped_pos
	camera.look_at(focus, Vector3.UP)


func _get_ocean_height_at(pos: Vector3) -> float:
	if _player != null and _player.ocean != null:
		return _player.ocean.get_wave_height(pos)
	return 0.0


func get_look_yaw() -> float:
	return _look_yaw


func get_look_basis() -> Basis:
	return Basis(Vector3.UP, _look_yaw) * Basis(Vector3.RIGHT, _look_pitch)


func add_yaw_offset(delta_yaw: float) -> void:
	_look_yaw += delta_yaw


func lerp_look_yaw_toward(target_yaw: float, weight: float) -> void:
	_look_yaw = lerp_angle(_look_yaw, target_yaw, clampf(weight, 0.0, 1.0))


func get_current_profile() -> CameraProfile:
	return _current_profile
