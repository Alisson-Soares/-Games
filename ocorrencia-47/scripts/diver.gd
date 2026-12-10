extends CharacterBody3D
class_name Diver

@export var ocean: Node3D
@export var camera_controller: Node3D
@export var tether_cable: Node3D

@export_group("Swimming 6DOF")
@export var max_swim_speed: float = 4.6
@export var swim_speed: float = 4.6
@export var surface_swim_speed: float = 3.8
@export var vertical_swim_speed: float = 3.5
@export var swim_accel: float = 9.0
@export var water_drag: float = 3.2
@export var sea_current: Vector2 = Vector2(0.20, 0.08)

@export_group("Surface Coherence")
@export var surface_eye_clearance: float = 0.25
@export var surface_buoyancy_strength: float = 18.0
@export var surface_damping: float = 6.5
@export var air_gravity: float = 14.0
@export var hide_visuals_in_first_person: bool = true

var is_active: bool = false
var is_submerged: bool = false

var _collision_shape: CollisionShape3D
var _head_anchor: Marker3D
var _visuals: Node3D


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING

	if ocean == null:
		ocean = get_node_or_null("../Ocean") as Node3D
	if camera_controller == null:
		camera_controller = get_node_or_null("../CameraRig") as Node3D
	if tether_cable == null:
		tether_cable = get_node_or_null("../TetherCable") as Node3D

	_collision_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	_head_anchor = get_node_or_null("HeadAnchor") as Marker3D
	_visuals = get_node_or_null("Visuals") as Node3D

	exit_water()


func enter_water(spawn_pos: Vector3, initial_yaw: float) -> void:
	is_active = true
	is_submerged = false
	global_position = spawn_pos
	rotation = Vector3(0.0, initial_yaw, 0.0)
	velocity = Vector3.ZERO
	visible = true
	if _visuals != null:
		_visuals.visible = not hide_visuals_in_first_person
	if _collision_shape != null:
		_collision_shape.disabled = false
	set_physics_process(true)


func exit_water() -> void:
	is_active = false
	is_submerged = false
	velocity = Vector3.ZERO
	visible = false
	if _collision_shape != null:
		_collision_shape.disabled = true
	set_physics_process(false)


func get_head_anchor() -> Marker3D:
	return _head_anchor


func get_depth() -> float:
	if ocean == null or not ocean.has_method("get_wave_height"):
		return 0.0
	var eye_offset: float = _head_anchor.position.y if _head_anchor != null else 0.55
	var wave_y: float = ocean.get_wave_height(global_position.x, global_position.z)
	return maxf(0.0, wave_y - (global_position.y + eye_offset))


func get_current_swim_speed() -> float:
	return velocity.length()


func _physics_process(delta: float) -> void:
	if not is_active or ocean == null:
		return

	var wave_y: float = 0.0
	var wave_vy: float = 0.0
	if ocean.has_method("get_wave_state"):
		var wave_state: Vector2 = ocean.get_wave_state(global_position.x, global_position.z)
		wave_y = wave_state.x
		wave_vy = wave_state.y
	elif ocean.has_method("get_wave_height"):
		wave_y = ocean.get_wave_height(global_position.x, global_position.z)

	var eye_offset: float = _head_anchor.position.y if _head_anchor != null else 0.55
	var eye_y: float = global_position.y + eye_offset
	var surface_body_y: float = wave_y - (eye_offset - surface_eye_clearance)
	is_submerged = eye_y < wave_y - 0.05

	var move_z: float = Input.get_axis("move_backward", "move_forward")
	var move_x: float = Input.get_axis("move_left", "move_right")
	var move_y: float = Input.get_axis("dive_down", "swim_up")

	var aim_basis: Basis = global_basis
	if camera_controller != null and camera_controller.has_method("get_aim_basis"):
		aim_basis = camera_controller.get_aim_basis()

	var flat_fwd := Vector3(-aim_basis.z.x, 0.0, -aim_basis.z.z)
	if flat_fwd.length_squared() > 0.0001:
		flat_fwd = flat_fwd.normalized()
		rotation.y = atan2(-flat_fwd.x, -flat_fwd.z)

	var aim_fwd: Vector3 = -aim_basis.z
	var aim_right: Vector3 = aim_basis.x
	var at_surface: bool = global_position.y >= surface_body_y - 0.28

	# Prevent swimming upward into the sky when looking up at the surface
	if at_surface:
		if aim_fwd.y > 0.0:
			aim_fwd.y = 0.0
			if aim_fwd.length_squared() > 0.0001:
				aim_fwd = aim_fwd.normalized()
		if move_y > 0.0:
			move_y = 0.0

	var base_speed: float = surface_swim_speed if at_surface else swim_speed
	var speed_cap: float = minf(surface_swim_speed, max_swim_speed) if at_surface else max_swim_speed

	var input_vel: Vector3 = (
		aim_fwd * (move_z * base_speed)
		+ aim_right * (move_x * base_speed)
		+ Vector3.UP * (move_y * vertical_swim_speed)
	)
	var input_len: float = input_vel.length()
	if input_len > speed_cap and input_len > 0.0001:
		input_vel = input_vel * (speed_cap / input_len)

	var current_vec := Vector3(sea_current.x, 0.0, sea_current.y)
	var desired_vel: Vector3 = input_vel + current_vec
	if tether_cable != null and tether_cable.has_method("filter_diver_desired_velocity"):
		desired_vel = tether_cable.filter_diver_desired_velocity(desired_vel)

	var has_input: bool = absf(move_z) > 0.01 or absf(move_x) > 0.01 or absf(move_y) > 0.01
	var blend_rate: float = swim_accel if has_input else water_drag
	velocity = velocity.lerp(desired_vel, 1.0 - exp(-blend_rate * delta))

	var swim_only_vel: Vector3 = velocity - current_vec
	var swim_only_len: float = swim_only_vel.length()
	if swim_only_len > speed_cap and swim_only_len > 0.0001:
		velocity = swim_only_vel * (speed_cap / swim_only_len) + current_vec

	var trying_to_dive: bool = move_y < -0.01 or (move_z > 0.01 and (-aim_basis.z).y < -0.25)
	if global_position.y > surface_body_y:
		velocity.y -= air_gravity * delta
		if global_position.y > surface_body_y + 0.25:
			velocity.y = minf(velocity.y, 0.0)
	elif at_surface and not trying_to_dive:
		var height_error: float = surface_body_y - global_position.y
		velocity.y += (height_error * surface_buoyancy_strength + (wave_vy - velocity.y) * surface_damping) * delta

	if tether_cable != null and tether_cable.has_method("apply_diver_tether"):
		velocity = tether_cable.apply_diver_tether(velocity, delta)

	move_and_slide()

	if global_position.y > surface_body_y + 0.45:
		global_position.y = surface_body_y + 0.45
		velocity.y = minf(velocity.y, 0.0)
