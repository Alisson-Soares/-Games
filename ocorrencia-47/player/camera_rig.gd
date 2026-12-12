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
@export var walk_eye_height: float = 0.62
@export var swim_eye_height: float = 0.48
@export var pilot_tp_distance: float = 9.5
@export var pilot_tp_height: float = 5.0
@export var min_height_above_water: float = 0.85

@onready var camera: Camera3D = $Camera3D as Camera3D

var _player: Player = null
var _look_yaw: float = 0.0
var _look_pitch: float = 0.0
var _pilot_orbit_yaw: float = 0.0
var _pilot_orbit_pitch: float = -0.35
var _current_profile: CameraProfile = CameraProfile.WALK_FP


func _ready() -> void:
	_player = get_parent() as Player
	if not DisplayServer.get_name().to_lower().contains("headless"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_look_yaw = deg_to_rad(90.0)


func handle_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.physical_keycode == KEY_ESCAPE:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return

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
	match _current_profile:
		CameraProfile.WALK_FP, CameraProfile.WALK_TP_FUTURE:
			_apply_first_person(walk_eye_height)
		CameraProfile.SWIM_FP:
			_apply_first_person(swim_eye_height)
		CameraProfile.PILOT_CABIN_FP:
			_apply_pilot_cabin_fp()
		CameraProfile.PILOT_BOAT_TP:
			_apply_pilot_boat_tp(delta)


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


func _apply_first_person(eye_height: float) -> void:
	position = Vector3(0.0, eye_height, 0.0)
	global_basis = Basis(Vector3.UP, _look_yaw) * Basis(Vector3.RIGHT, _look_pitch)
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

	var focus: Vector3 = _player.boat.global_position + Vector3(0.0, 0.9, 0.0)
	var orbit_basis := Basis(Vector3.UP, _player.boat.rotation.y + _pilot_orbit_yaw) * Basis(Vector3.RIGHT, _pilot_orbit_pitch)
	var desired_pos: Vector3 = focus + orbit_basis * Vector3(0.0, 0.0, pilot_tp_distance) + Vector3(0.0, pilot_tp_height * 0.25, 0.0)

	var min_y: float = _get_ocean_height_at(desired_pos) + min_height_above_water
	if desired_pos.y < min_y:
		desired_pos.y = min_y

	var smooth_alpha: float = 1.0 - exp(-10.0 * delta)
	camera.global_position = camera.global_position.lerp(desired_pos, smooth_alpha)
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


func get_current_profile() -> CameraProfile:
	return _current_profile
