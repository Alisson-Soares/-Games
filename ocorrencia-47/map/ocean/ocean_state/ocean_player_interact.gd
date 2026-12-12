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
	var target_surface_y: float = get_surface_float_y(water_y)

	# Regime 1 — No ar acima da onda: aplica gravidade real para retornar à água.
	if player_pos.y > target_surface_y + above_surface_margin:
		var start_vy: float = minf(current_velocity.y, desired_velocity.y)
		var fall_vy: float = maxf(start_vy - air_gravity * delta, -max_fall_speed)
		return Vector3(desired_velocity.x, fall_vy, desired_velocity.z)

	# Regime 2 — Faixa de superfície: mergulha se pedido, ou acompanha a onda suavemente.
	if player_pos.y >= target_surface_y - underwater_margin:
		if desired_velocity.y < -0.1:
			return desired_velocity
		var height_error: float = target_surface_y - player_pos.y
		var surface_vy: float = clampf(
			height_error * surface_follow_stiffness,
			-max_surface_vertical_speed,
			max_surface_vertical_speed
		)
		return Vector3(desired_velocity.x, surface_vy, desired_velocity.z)

	# Regime 3 — Totalmente submerso: nado 6DOF puro e normalizado.
	return desired_velocity
