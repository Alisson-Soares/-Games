class_name Ocean
extends Node3D
## Orquestrador do oceano e interface pública de altura, normal, corrente, fundo do mar e máscara do barco.

@export var ocean_mesh_snap_step: float = 1.5

@onready var ocean_mesh: MeshInstance3D = $OceanMesh as MeshInstance3D
@onready var waves_node: OceanWavesNode = $OceanStateMachine/WavesNode as OceanWavesNode
@onready var seabed_node: OceanSeabedNode = $OceanStateMachine/SeabedNode as OceanSeabedNode
@onready var player_interact: OceanPlayerInteract = $OceanStateMachine/PlayerInteract as OceanPlayerInteract


func _ready() -> void:
	add_to_group(&"ocean")


func _process(_delta: float) -> void:
	if ocean_mesh == null or not is_inside_tree():
		return
	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null:
		return
	var step: float = maxf(ocean_mesh_snap_step, 0.25)
	var snap_x: float = snappedf(cam.global_position.x, step)
	var snap_z: float = snappedf(cam.global_position.z, step)
	ocean_mesh.global_position = Vector3(snap_x, global_position.y, snap_z)


func get_wave_height(world_position: Vector3) -> float:
	if waves_node == null:
		return global_position.y
	return waves_node.get_wave_height(world_position, global_position.y)


func get_wave_normal(world_position: Vector3) -> Vector3:
	if waves_node == null:
		return Vector3.UP
	return waves_node.get_wave_normal(world_position)


func get_wave_displacement(world_position: Vector3) -> Vector3:
	if waves_node == null:
		return Vector3.ZERO
	return waves_node.get_wave_displacement(world_position)


func get_wave_time() -> float:
	if waves_node == null:
		return 0.0
	return waves_node.wave_time


func set_wave_calm_zones(zones: Array[Vector4]) -> void:
	if waves_node != null:
		waves_node.set_calm_zones(zones)


func add_wave_calm_zone(world_position: Vector3, inner_radius: float, outer_radius: float) -> void:
	if waves_node != null:
		waves_node.add_calm_zone(world_position, inner_radius, outer_radius)


func clear_wave_calm_zones() -> void:
	if waves_node != null:
		waves_node.clear_calm_zones()


func get_wave_calm_factor(world_position: Vector3) -> float:
	if waves_node == null:
		return 1.0
	return waves_node.get_wave_calm_factor(Vector2(world_position.x, world_position.z))


func update_boat_water_mask(
	enabled: bool,
	boat_global_transform: Transform3D,
	cabin_center_local: Vector3,
	cabin_half_extents: Vector3,
	water_mask_enabled: bool,
	water_mask_shape_type: int,
	water_mask_inv_transform: Transform3D,
	water_mask_params: Vector4,
	water_mask_taper: Vector2
) -> void:
	if waves_node != null:
		waves_node.update_boat_water_mask(
			enabled,
			boat_global_transform,
			cabin_center_local,
			cabin_half_extents,
			water_mask_enabled,
			water_mask_shape_type,
			water_mask_inv_transform,
			water_mask_params,
			water_mask_taper
		)


func update_bow_wake_trail(
	active: bool,
	world_pos: Vector3,
	bow_half_width: float,
	strength: float,
	segment_spacing: float = 1.2,
	max_life: float = 3.0
) -> void:
	if waves_node != null:
		waves_node.update_bow_wake_trail(
			active,
			world_pos,
			bow_half_width,
			strength,
			segment_spacing,
			max_life
		)


func is_point_inside_cabin(world_position: Vector3) -> bool:
	if waves_node == null:
		return false
	return waves_node.is_point_inside_cabin(world_position)


func is_point_blocked_by_boat(world_position: Vector3) -> bool:
	if waves_node == null:
		return false
	return waves_node.is_point_blocked_by_boat(world_position)


func get_player_interact() -> OceanPlayerInteract:
	return player_interact


func get_player_surface_y(world_position: Vector3) -> float:
	var water_y: float = get_wave_height(world_position)
	if player_interact == null:
		return water_y - 0.40
	return player_interact.get_surface_float_y(water_y)


func should_player_enter_water(player_pos: Vector3, is_on_boat: bool) -> bool:
	var water_y: float = get_wave_height(player_pos)
	var blocked: bool = is_point_blocked_by_boat(player_pos)
	if player_interact == null:
		return not is_on_boat and not blocked and player_pos.y <= water_y - 0.20
	return player_interact.should_enter_water(player_pos, water_y, is_on_boat, blocked)


func notify_player_water_entry(entry_vertical_velocity: float) -> void:
	if player_interact != null:
		player_interact.notify_water_entry(entry_vertical_velocity)


func apply_water_buoyancy_to_body(
	body: RigidBody3D,
	delta: float,
	float_depth: float = 0.25,
	buoyancy_strength: float = 16.0,
	linear_drag: float = 2.8,
	angular_drag: float = 3.2
) -> bool:
	if body == null or delta <= 0.0:
		return false
	var water_y: float = get_wave_height(body.global_position)
	var submersion: float = water_y - (body.global_position.y - float_depth)
	if submersion <= 0.0:
		return false

	var clamped_sub: float = clampf(submersion, 0.0, 2.0)
	var up_force: float = clamped_sub * buoyancy_strength * body.mass
	body.apply_central_force(Vector3.UP * up_force)

	var h_damp: float = exp(-linear_drag * delta)
	var v_damp: float = exp(-linear_drag * 1.15 * delta)
	body.linear_velocity = Vector3(
		body.linear_velocity.x * h_damp,
		body.linear_velocity.y * v_damp,
		body.linear_velocity.z * h_damp
	)
	body.angular_velocity *= exp(-angular_drag * delta)
	return true


func compute_player_swim_velocity(
	player_pos: Vector3,
	current_velocity: Vector3,
	desired_velocity: Vector3,
	delta: float
) -> Vector3:
	var water_y: float = get_wave_height(player_pos)
	if player_interact == null:
		return desired_velocity
	return player_interact.compute_swim_velocity(player_pos, current_velocity, desired_velocity, water_y, delta)


func get_current_velocity(_world_position: Vector3) -> Vector3:
	return Vector3.ZERO


func generate_seabed(seed_value: int, radius: float = -1.0, start_pos: Vector3 = Vector3.ZERO) -> Dictionary:
	if seabed_node == null:
		return {}
	return seabed_node.generate(seed_value, radius, start_pos)


func get_seabed_height(world_position: Vector3) -> float:
	if seabed_node == null:
		return -10.0
	return seabed_node.get_height_at(world_position.x, world_position.z)


func get_depth_at(x: float, z: float) -> float:
	if seabed_node == null:
		return 10.0
	return seabed_node.get_depth_at(x, z)


func get_water_column_depth(world_position: Vector3) -> float:
	var surface_y: float = get_wave_height(world_position)
	var floor_y: float = get_seabed_height(world_position)
	return maxf(surface_y - floor_y, 0.0)


func get_biome_at(x: float, z: float) -> SeabedBiomes.PrimaryBiome:
	if seabed_node == null:
		return SeabedBiomes.PrimaryBiome.SHALLOW
	return seabed_node.get_biome_at(x, z)


func get_biome_name_at(x: float, z: float) -> String:
	if seabed_node == null:
		return "Águas Rasas"
	return seabed_node.get_biome_name_at(x, z)


func get_seabed_info_at(x: float, z: float) -> Dictionary:
	if seabed_node == null:
		return {}
	return seabed_node.get_seabed_info_at(x, z)


func get_seabed_proportions() -> Dictionary:
	if seabed_node == null:
		return {}
	return seabed_node.get_proportions_summary()


func get_operational_radius() -> float:
	if seabed_node == null:
		return 280.0
	return seabed_node.operational_radius


func is_navigable_for_boat(world_position: Vector3, min_depth: float = 1.8) -> bool:
	if seabed_node == null:
		return true
	return seabed_node.is_navigable_for_boat(world_position.x, world_position.z, min_depth)


func get_seabed_terrain() -> SeabedChunkTerrain:
	if seabed_node == null:
		return null
	return seabed_node.get_seabed_terrain()
