extends Node3D
class_name CameraController

enum CameraMode {
	THIRD_PERSON_BOAT,
	FIRST_PERSON,
	FIRST_PERSON_BOAT,
}

signal mode_changed(new_mode: CameraMode, previous_mode: CameraMode)

@export var current_mode: CameraMode = CameraMode.THIRD_PERSON_BOAT
@export var boat_target: Node3D
@export var ocean: Node3D
@export var first_person_anchor: Node3D
@export var boat_first_person_anchor: Node3D

@export_group("Third Person Orbit")
@export var follow_distance: float = 11.5
@export var min_distance: float = 5.5
@export var max_distance: float = 18.0
@export var zoom_step: float = 1.0
@export var pivot_height_offset: float = 1.0
@export var default_pitch_deg: float = 20.0
@export var min_pitch_deg: float = -10.0
@export var max_pitch_deg: float = 75.0
@export var mouse_sensitivity: float = 0.0035
@export var invert_y: bool = false
@export var horizontal_smoothness: float = 10.0
@export var vertical_smoothness: float = 3.0
@export var orbit_smoothness: float = 20.0
@export var distance_smoothness: float = 10.0

@export_group("First Person")
@export var fp_min_pitch_deg: float = -82.0
@export var fp_max_pitch_deg: float = 82.0
@export var fp_mouse_sensitivity: float = 0.003
@export var fp_look_smoothness: float = 28.0

@export_group("Boat First Person")
@export var boat_fp_max_yaw_deg: float = 115.0
@export var boat_fp_min_pitch_deg: float = -32.0
@export var boat_fp_max_pitch_deg: float = 42.0
@export var boat_fp_mouse_sensitivity: float = 0.0028
@export var boat_fp_look_smoothness: float = 24.0
@export var boat_fp_speed_fov_boost: float = 9.0

@export_group("Water Clearance")
@export var water_clearance: float = 0.85
@export var water_probe_radius: float = 0.75

@export_group("Boat Speed Effects")
@export var base_fov: float = 65.0
@export var max_speed_fov_boost: float = 20.0
@export var max_speed_distance_boost: float = 5.5
@export var speed_effect_threshold: float = 0.22
@export var speed_effect_smoothness: float = 4.5
@export var speed_fx_rect: ColorRect

var _camera: Camera3D
var _mouse_captured: bool = false

var _target_yaw: float = 0.0
var _smooth_yaw: float = 0.0
var _target_pitch: float = 0.35
var _smooth_pitch: float = 0.35
var _target_distance: float = 11.5
var _current_distance: float = 11.5
var _smooth_pivot: Vector3 = Vector3.ZERO
var _target_fp_pitch: float = 0.0
var _smooth_fp_pitch: float = 0.0
var _target_boat_fp_yaw: float = 0.0
var _smooth_boat_fp_yaw: float = 0.0
var _target_boat_fp_pitch: float = -0.04
var _smooth_boat_fp_pitch: float = -0.04
var _previous_mode: CameraMode = CameraMode.THIRD_PERSON_BOAT
var _speed_effect_blend: float = 0.0
var _speed_fx_time: float = 0.0


func _ready() -> void:
	# Run after Ocean (-10) and Boat (0) so wave heights and boat pose are up to date
	process_physics_priority = 10

	if boat_target == null:
		boat_target = get_node_or_null("../Boat") as Node3D
	if ocean == null:
		ocean = get_node_or_null("../Ocean") as Node3D
	if first_person_anchor == null and boat_target != null:
		first_person_anchor = boat_target.get_node_or_null("FirstPersonAnchor") as Node3D
	if boat_first_person_anchor == null and boat_target != null:
		boat_first_person_anchor = boat_target.get_node_or_null("FirstPersonAnchor") as Node3D
	if speed_fx_rect == null:
		speed_fx_rect = get_node_or_null("../OverlayLayer/SpeedLinesOverlay") as ColorRect

	_camera = get_node_or_null("Camera3D") as Camera3D
	if _camera != null:
		_camera.near = 0.05
		_camera.fov = base_fov
		_camera.make_current()
	_apply_speed_camera_fx()

	_target_distance = clampf(follow_distance, min_distance, max_distance)
	_current_distance = _target_distance
	_target_pitch = clampf(deg_to_rad(default_pitch_deg), deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	_smooth_pitch = _target_pitch

	if boat_target != null:
		var fwd: Vector3 = -boat_target.global_basis.z
		fwd.y = 0.0
		if fwd.length_squared() > 0.001:
			fwd = fwd.normalized()
			_target_yaw = atan2(-fwd.x, -fwd.z)
			_smooth_yaw = _target_yaw
		_smooth_pivot = boat_target.global_position + Vector3.UP * pivot_height_offset

	_enter_mode(current_mode)

	if current_mode == CameraMode.THIRD_PERSON_BOAT and boat_target != null:
		var initial_pos: Vector3 = _compute_third_person_position()
		global_position = _enforce_water_clearance(initial_pos, _smooth_pivot)
		look_at(_smooth_pivot, Vector3.UP)
	elif current_mode == CameraMode.FIRST_PERSON:
		_update_first_person(0.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		set_mouse_captured(false)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
			if is_mouse_captured():
				set_mouse_captured(false)
				get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not is_mouse_captured():
			set_mouse_captured(true)
			get_viewport().set_input_as_handled()
			return

	match current_mode:
		CameraMode.THIRD_PERSON_BOAT:
			_handle_third_person_input(event)
		CameraMode.FIRST_PERSON:
			_handle_first_person_input(event)
		CameraMode.FIRST_PERSON_BOAT:
			_handle_boat_first_person_input(event)


func _physics_process(delta: float) -> void:
	match current_mode:
		CameraMode.THIRD_PERSON_BOAT:
			_update_third_person_boat(delta)
		CameraMode.FIRST_PERSON:
			_update_first_person(delta)
		CameraMode.FIRST_PERSON_BOAT:
			_update_boat_first_person(delta)


func set_mode(new_mode: CameraMode) -> void:
	if new_mode == current_mode:
		return
	var previous_mode: CameraMode = current_mode
	_previous_mode = previous_mode
	_exit_mode(previous_mode)
	current_mode = new_mode
	_enter_mode(new_mode)
	if _camera != null:
		_camera.make_current()
	mode_changed.emit(new_mode, previous_mode)


func get_mode() -> CameraMode:
	return current_mode


func set_boat_target(new_target: Node3D) -> void:
	boat_target = new_target


func set_first_person_anchor(anchor: Node3D) -> void:
	first_person_anchor = anchor


func set_mouse_captured(captured: bool) -> void:
	_mouse_captured = captured
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


func is_mouse_captured() -> bool:
	return _mouse_captured and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func set_look_yaw(yaw: float) -> void:
	_target_yaw = wrapf(yaw, -PI, PI)
	_smooth_yaw = _target_yaw


func get_aim_yaw() -> float:
	if current_mode == CameraMode.FIRST_PERSON_BOAT:
		var fwd := -global_basis.z
		fwd.y = 0.0
		if fwd.length_squared() > 0.0001:
			fwd = fwd.normalized()
			return atan2(-fwd.x, -fwd.z)
	return _smooth_yaw


func get_aim_basis() -> Basis:
	if current_mode == CameraMode.FIRST_PERSON:
		return Basis.from_euler(Vector3(_smooth_fp_pitch, _smooth_yaw, 0.0), EULER_ORDER_YXZ)
	return global_basis


func get_camera() -> Camera3D:
	return _camera


func _enter_mode(mode: CameraMode) -> void:
	match mode:
		CameraMode.THIRD_PERSON_BOAT:
			if boat_target != null:
				if _previous_mode == CameraMode.FIRST_PERSON_BOAT:
					var fwd: Vector3 = -boat_target.global_basis.z
					fwd.y = 0.0
					if fwd.length_squared() > 0.0001:
						fwd = fwd.normalized()
						_target_yaw = atan2(-fwd.x, -fwd.z)
						_smooth_yaw = _target_yaw
				_smooth_pivot = boat_target.global_position + Vector3.UP * pivot_height_offset
				var pos: Vector3 = _compute_third_person_position()
				global_position = _enforce_water_clearance(pos, _smooth_pivot)
				look_at(_smooth_pivot, Vector3.UP)
			set_mouse_captured(true)
		CameraMode.FIRST_PERSON:
			_target_fp_pitch = 0.0
			_smooth_fp_pitch = 0.0
			_speed_effect_blend = 0.0
			_apply_speed_camera_fx()
			if first_person_anchor != null:
				global_position = first_person_anchor.global_position
				global_basis = Basis.from_euler(Vector3(_smooth_fp_pitch, _smooth_yaw, 0.0), EULER_ORDER_YXZ)
			set_mouse_captured(true)
		CameraMode.FIRST_PERSON_BOAT:
			_target_boat_fp_yaw = 0.0
			_smooth_boat_fp_yaw = 0.0
			_target_boat_fp_pitch = -0.04
			_smooth_boat_fp_pitch = -0.04
			_update_boat_first_person(0.0)
			set_mouse_captured(true)


func _exit_mode(_mode: CameraMode) -> void:
	pass


func _handle_third_person_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_target_distance = clampf(_target_distance - zoom_step, min_distance, max_distance)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_target_distance = clampf(_target_distance + zoom_step, min_distance, max_distance)
	elif event is InputEventMouseMotion and is_mouse_captured():
		var mm := event as InputEventMouseMotion
		_target_yaw = wrapf(_target_yaw - mm.relative.x * mouse_sensitivity, -PI, PI)
		var y_sign: float = -1.0 if invert_y else 1.0
		_target_pitch = clampf(
			_target_pitch + mm.relative.y * mouse_sensitivity * y_sign,
			deg_to_rad(min_pitch_deg),
			deg_to_rad(max_pitch_deg)
		)


func _handle_first_person_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and is_mouse_captured():
		var mm := event as InputEventMouseMotion
		_target_yaw = wrapf(_target_yaw - mm.relative.x * fp_mouse_sensitivity, -PI, PI)
		var y_sign: float = -1.0 if invert_y else 1.0
		_target_fp_pitch = clampf(
			_target_fp_pitch - mm.relative.y * fp_mouse_sensitivity * y_sign,
			deg_to_rad(fp_min_pitch_deg),
			deg_to_rad(fp_max_pitch_deg)
		)


func _handle_boat_first_person_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and is_mouse_captured():
		var mm := event as InputEventMouseMotion
		var max_yaw_rad: float = deg_to_rad(boat_fp_max_yaw_deg)
		_target_boat_fp_yaw = clampf(
			_target_boat_fp_yaw - mm.relative.x * boat_fp_mouse_sensitivity,
			-max_yaw_rad,
			max_yaw_rad
		)
		var y_sign: float = -1.0 if invert_y else 1.0
		_target_boat_fp_pitch = clampf(
			_target_boat_fp_pitch - mm.relative.y * boat_fp_mouse_sensitivity * y_sign,
			deg_to_rad(boat_fp_min_pitch_deg),
			deg_to_rad(boat_fp_max_pitch_deg)
		)


func _update_third_person_boat(delta: float) -> void:
	if boat_target == null:
		return

	var target_pos: Vector3 = boat_target.global_position
	var h_blend: float = 1.0 - exp(-horizontal_smoothness * delta)
	var v_blend: float = 1.0 - exp(-vertical_smoothness * delta)
	_smooth_pivot.x = lerpf(_smooth_pivot.x, target_pos.x, h_blend)
	_smooth_pivot.z = lerpf(_smooth_pivot.z, target_pos.z, h_blend)
	_smooth_pivot.y = lerpf(_smooth_pivot.y, target_pos.y + pivot_height_offset, v_blend)

	var orbit_blend: float = 1.0 - exp(-orbit_smoothness * delta)
	_smooth_yaw = lerp_angle(_smooth_yaw, _target_yaw, orbit_blend)
	_smooth_pitch = lerpf(_smooth_pitch, _target_pitch, orbit_blend)
	_current_distance = lerpf(_current_distance, _target_distance, 1.0 - exp(-distance_smoothness * delta))

	var speed_ratio: float = float(boat_target.get_speed_ratio()) if boat_target.has_method("get_speed_ratio") else 0.0
	var target_fx: float = clampf((speed_ratio - speed_effect_threshold) / maxf(1.0 - speed_effect_threshold, 0.05), 0.0, 1.0)
	_speed_effect_blend = lerpf(_speed_effect_blend, target_fx, 1.0 - exp(-speed_effect_smoothness * delta))
	_speed_fx_time += delta * (1.0 + _speed_effect_blend * 2.5)
	_apply_speed_camera_fx()

	var desired_pos: Vector3 = _compute_third_person_position()
	desired_pos = _enforce_water_clearance(desired_pos, _smooth_pivot)

	global_position = desired_pos
	look_at(_smooth_pivot, Vector3.UP)


func _update_first_person(delta: float) -> void:
	if _speed_effect_blend > 0.001:
		_speed_effect_blend = 0.0
		_apply_speed_camera_fx()
	if first_person_anchor == null:
		return

	var look_blend: float = 1.0 - exp(-fp_look_smoothness * delta) if delta > 0.0 else 1.0
	_smooth_yaw = lerp_angle(_smooth_yaw, _target_yaw, look_blend)
	_smooth_fp_pitch = lerpf(_smooth_fp_pitch, _target_fp_pitch, look_blend)

	global_position = first_person_anchor.global_position
	global_basis = Basis.from_euler(Vector3(_smooth_fp_pitch, _smooth_yaw, 0.0), EULER_ORDER_YXZ)


func _update_boat_first_person(delta: float) -> void:
	var speed_ratio: float = float(boat_target.get_speed_ratio()) if (boat_target != null and boat_target.has_method("get_speed_ratio")) else 0.0
	var target_fx: float = clampf((speed_ratio - speed_effect_threshold) / maxf(1.0 - speed_effect_threshold, 0.05), 0.0, 1.0)
	if delta > 0.0:
		_speed_effect_blend = lerpf(_speed_effect_blend, target_fx, 1.0 - exp(-speed_effect_smoothness * delta))
		_speed_fx_time += delta * (1.0 + _speed_effect_blend * 2.5)
	_apply_speed_camera_fx(boat_fp_speed_fov_boost)

	if boat_first_person_anchor == null:
		return

	var look_blend: float = 1.0 - exp(-boat_fp_look_smoothness * delta) if delta > 0.0 else 1.0
	_smooth_boat_fp_yaw = lerpf(_smooth_boat_fp_yaw, _target_boat_fp_yaw, look_blend)
	_smooth_boat_fp_pitch = lerpf(_smooth_boat_fp_pitch, _target_boat_fp_pitch, look_blend)

	global_position = boat_first_person_anchor.global_position
	var base_basis: Basis = boat_target.global_basis.orthonormalized() if boat_target != null else boat_first_person_anchor.global_basis.orthonormalized()
	var local_look := Basis.from_euler(Vector3(_smooth_boat_fp_pitch, _smooth_boat_fp_yaw, 0.0), EULER_ORDER_YXZ)
	global_basis = base_basis * local_look


func _apply_speed_camera_fx(fov_boost_override: float = -1.0) -> void:
	var fov_boost: float = max_speed_fov_boost if fov_boost_override < 0.0 else fov_boost_override
	if _camera != null:
		_camera.fov = base_fov + fov_boost * _speed_effect_blend

	if speed_fx_rect != null:
		speed_fx_rect.visible = _speed_effect_blend > 0.02
		var mat := speed_fx_rect.material as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("intensity", _speed_effect_blend)
			mat.set_shader_parameter("time_sec", _speed_fx_time)


func _compute_third_person_position() -> Vector3:
	var cos_p: float = cos(_smooth_pitch)
	var look_dir := Vector3(
		-sin(_smooth_yaw) * cos_p,
		-sin(_smooth_pitch),
		-cos(_smooth_yaw) * cos_p
	)
	var effective_dist: float = _current_distance + max_speed_distance_boost * _speed_effect_blend
	return _smooth_pivot - look_dir * effective_dist


func _enforce_water_clearance(cam_pos: Vector3, pivot: Vector3) -> Vector3:
	if ocean == null or not ocean.has_method("get_wave_height"):
		return cam_pos

	var max_wave_y: float = ocean.get_wave_height(cam_pos.x, cam_pos.z)

	if water_probe_radius > 0.0:
		var to_pivot := Vector2(pivot.x - cam_pos.x, pivot.z - cam_pos.z)
		var dir: Vector2 = to_pivot.normalized() if to_pivot.length_squared() > 0.0001 else Vector2(0.0, -1.0)
		var side := Vector2(-dir.y, dir.x)

		var p_fwd: Vector2 = Vector2(cam_pos.x, cam_pos.z) + dir * water_probe_radius
		var p_left: Vector2 = Vector2(cam_pos.x, cam_pos.z) + side * water_probe_radius
		var p_right: Vector2 = Vector2(cam_pos.x, cam_pos.z) - side * water_probe_radius

		max_wave_y = maxf(max_wave_y, ocean.get_wave_height(p_fwd.x, p_fwd.y))
		max_wave_y = maxf(max_wave_y, ocean.get_wave_height(p_left.x, p_left.y))
		max_wave_y = maxf(max_wave_y, ocean.get_wave_height(p_right.x, p_right.y))

	var min_y: float = max_wave_y + water_clearance
	if cam_pos.y < min_y:
		cam_pos.y = min_y
	return cam_pos
