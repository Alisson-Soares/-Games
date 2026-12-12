class_name OceanPlayerInteract
extends Node
## Interação física e de superfície entre o mar (ondas) e o jogador.

@export var surface_float_depth: float = 0.40
@export var water_enter_depth: float = 0.20
@export var above_surface_margin: float = 0.12
@export var underwater_margin: float = 0.18
@export var air_gravity: float = 14.0
@export var max_fall_speed: float = 12.0
@export var surface_follow_stiffness: float = 6.5
@export var max_surface_vertical_speed: float = 4.5

@export_group("Aquatic Drag & Entry")
@export var water_drag_horizontal: float = 3.2
@export var water_drag_vertical: float = 4.0
@export var swim_acceleration: float = 7.5
@export var entry_plunge_duration: float = 0.55
@export var entry_buoyancy_accel: float = 9.5

var _entry_plunge_timer: float = 0.0


func notify_water_entry(entry_vertical_velocity: float) -> void:
	if entry_vertical_velocity < -0.5:
		_entry_plunge_timer = clampf(absf(entry_vertical_velocity) * 0.10, 0.22, entry_plunge_duration)
	else:
		_entry_plunge_timer = 0.0


func get_surface_float_y(water_y: float) -> float:
	return water_y - surface_float_depth


func should_enter_water(
	player_pos: Vector3,
	water_y: float,
	is_on_boat: bool,
	is_blocked_by_boat: bool
) -> bool:
	if is_on_boat or is_blocked_by_boat:
		return false
	return player_pos.y <= water_y - water_enter_depth


func compute_swim_velocity(
	player_pos: Vector3,
	current_velocity: Vector3,
	desired_velocity: Vector3,
	water_y: float,
	delta: float
) -> Vector3:
	if _entry_plunge_timer > 0.0:
		_entry_plunge_timer = maxf(_entry_plunge_timer - delta, 0.0)

	var target_surface_y: float = get_surface_float_y(water_y)

	# Regime 1 — No ar acima da onda: aplica gravidade real para retornar à água.
	if player_pos.y > target_surface_y + above_surface_margin:
		var start_vy: float = minf(current_velocity.y, desired_velocity.y)
		var fall_vy: float = maxf(start_vy - air_gravity * delta, -max_fall_speed)
		return Vector3(desired_velocity.x, fall_vy, desired_velocity.z)

	# Suavização horizontal: acelera quando há comando, desacelera gradualmente até parar quando solto.
	var horiz_desired := Vector2(desired_velocity.x, desired_velocity.z)
	var horiz_current := Vector2(current_velocity.x, current_velocity.z)
	var horiz_next: Vector2
	if horiz_desired.length_squared() > 0.001:
		var accel_alpha: float = 1.0 - exp(-swim_acceleration * delta)
		horiz_next = horiz_current.lerp(horiz_desired, accel_alpha)
	else:
		var drag_factor: float = exp(-water_drag_horizontal * delta)
		horiz_next = horiz_current * drag_factor
		if horiz_next.length_squared() < 0.0004:
			horiz_next = Vector2.ZERO

	# Regime 2 — Faixa de superfície: afunda levemente na entrada e assenta na onda.
	if player_pos.y >= target_surface_y - underwater_margin:
		var next_vy: float = current_velocity.y
		if desired_velocity.y < -0.1:
			var dive_alpha: float = 1.0 - exp(-swim_acceleration * delta)
			next_vy = lerpf(current_velocity.y, desired_velocity.y, dive_alpha)
		elif _entry_plunge_timer > 0.0 and current_velocity.y < 0.0:
			var vert_drag: float = exp(-water_drag_vertical * 0.85 * delta)
			next_vy = current_velocity.y * vert_drag + entry_buoyancy_accel * delta
		else:
			var height_error: float = target_surface_y - player_pos.y
			var surface_vy: float = clampf(
				height_error * surface_follow_stiffness,
				-max_surface_vertical_speed,
				max_surface_vertical_speed
			)
			var settle_alpha: float = 1.0 - exp(-water_drag_vertical * delta)
			next_vy = lerpf(current_velocity.y, surface_vy, settle_alpha)
		return Vector3(horiz_next.x, next_vy, horiz_next.y)

	# Regime 3 — Totalmente submerso: nado 6DOF com inércia e frenagem gradual na água.
	var next_sub_vy: float = current_velocity.y
	if absf(desired_velocity.y) > 0.05:
		var sub_accel_alpha: float = 1.0 - exp(-swim_acceleration * delta)
		next_sub_vy = lerpf(current_velocity.y, desired_velocity.y, sub_accel_alpha)
	else:
		var sub_drag: float = exp(-water_drag_vertical * delta)
		next_sub_vy = current_velocity.y * sub_drag
		if _entry_plunge_timer > 0.0:
			next_sub_vy += entry_buoyancy_accel * delta
		if absf(next_sub_vy) < 0.02:
			next_sub_vy = 0.0
	return Vector3(horiz_next.x, next_sub_vy, horiz_next.y)
