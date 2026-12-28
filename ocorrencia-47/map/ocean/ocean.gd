class_name Ocean
extends Node3D
## Orquestrador do oceano e interface pública de altura, normal, corrente, fundo do mar e máscara do barco.

const MAX_WATER_LIGHTS: int = 8

@export var ocean_mesh_snap_step: float = 1.5
@export var water_light_transition_speed: float = 6.5

@onready var ocean_mesh: MeshInstance3D = $OceanMesh as MeshInstance3D
@onready var waves_node: OceanWavesNode = $OceanStateMachine/WavesNode as OceanWavesNode
@onready var seabed_node: OceanSeabedNode = $OceanStateMachine/SeabedNode as OceanSeabedNode
@onready var player_interact: OceanPlayerInteract = $OceanStateMachine/PlayerInteract as OceanPlayerInteract
@onready var marine_snow: MarineSnow = get_node_or_null(NodePath("Ambient/MarineSnow")) as MarineSnow

var _camera_underwater_blend: float = 0.0
var _active_water_light_count: int = 0
var _wl_pos_range := PackedVector4Array()
var _wl_dir_type := PackedVector4Array()
var _wl_refract_depth := PackedVector4Array()
var _wl_angles_curve := PackedVector4Array()
var _wl_color_energy := PackedVector4Array()
var _wl_entry_radius := PackedVector4Array()


func _ready() -> void:
	add_to_group(&"ocean")
	process_priority = 1
	_wl_pos_range.resize(MAX_WATER_LIGHTS)
	_wl_dir_type.resize(MAX_WATER_LIGHTS)
	_wl_refract_depth.resize(MAX_WATER_LIGHTS)
	_wl_angles_curve.resize(MAX_WATER_LIGHTS)
	_wl_color_energy.resize(MAX_WATER_LIGHTS)
	_wl_entry_radius.resize(MAX_WATER_LIGHTS)
	if ocean_mesh != null:
		var half_x: float = 144.0
		var half_z: float = 144.0
		if ocean_mesh.mesh is PlaneMesh:
			var plane_cfg: PlaneMesh = ocean_mesh.mesh as PlaneMesh
			half_x = plane_cfg.size.x * 0.5
			half_z = plane_cfg.size.y * 0.5
		var pad: float = 12.0
		ocean_mesh.custom_aabb = AABB(
			Vector3(-half_x - pad, -8.0, -half_z - pad),
			Vector3((half_x + pad) * 2.0, 16.0, (half_z + pad) * 2.0)
		)


func _process(delta: float) -> void:
	if not is_inside_tree():
		return
	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if ocean_mesh != null and cam != null:
		var step: float = maxf(ocean_mesh_snap_step, 0.25)
		var snap_x: float = snappedf(cam.global_position.x, step)
		var snap_z: float = snappedf(cam.global_position.z, step)
		ocean_mesh.global_position = Vector3(snap_x, global_position.y, snap_z)

	_update_camera_underwater_blend(cam, delta)
	_sync_water_light_influences()


func get_active_water_light_count() -> int:
	return _active_water_light_count


func sync_celestial_surface_lighting(
	sun_dir: Vector3,
	solar_color: Color,
	solar_horizon_color: Color,
	solar_intensity: float,
	moon_color: Color,
	moon_intensity: float,
	rain_weight: float = 0.0,
	moon_dir: Vector3 = Vector3.ZERO
) -> void:
	if waves_node != null:
		waves_node.sync_celestial_surface_lighting(
			sun_dir,
			solar_color,
			solar_horizon_color,
			solar_intensity,
			moon_color,
			moon_intensity,
			rain_weight,
			moon_dir
		)


func _update_camera_underwater_blend(cam: Camera3D, delta: float) -> void:
	if cam == null:
		_camera_underwater_blend = 0.0
		return
	var cam_pos: Vector3 = cam.global_position
	var water_y: float = get_wave_height(cam_pos)
	var inside_boat_mask: bool = is_point_blocked_by_boat(cam_pos)
	var submersion_m: float = maxf(water_y - cam_pos.y, 0.0) if not inside_boat_mask else 0.0
	var target_blend: float = 1.0 if submersion_m > 0.02 else 0.0
	var alpha: float = 1.0 - exp(-maxf(water_light_transition_speed, 0.1) * delta)
	_camera_underwater_blend = lerpf(_camera_underwater_blend, target_blend, alpha)
	if _camera_underwater_blend <= 0.005:
		_camera_underwater_blend = 0.0


func _sync_water_light_influences() -> void:
	var count: int = 0
	var water_level_y: float = global_position.y
	var nodes: Array[Node] = get_tree().get_nodes_in_group(&"water_light_influence")

	for node: Node in nodes:
		if not (node is WaterLightInfluence):
			continue
		var influence: WaterLightInfluence = node as WaterLightInfluence
		if not is_instance_valid(influence) or not influence.is_inside_tree():
			continue

		var entries: Array[Dictionary] = influence.collect_active_lights(water_level_y)
		influence.update_underwater_beams(water_level_y, _camera_underwater_blend, entries)

		for entry: Dictionary in entries:
			if count >= MAX_WATER_LIGHTS:
				break
			var pos: Vector3 = entry["position"] as Vector3
			var dir: Vector3 = entry["direction"] as Vector3
			var refract_dir: Vector3 = entry["refracted_direction"] as Vector3
			var entry_pt: Vector3 = entry["entry_point"] as Vector3
			var col: Color = entry["color"] as Color

			_wl_pos_range[count] = Vector4(pos.x, pos.y, pos.z, float(entry["range"]))
			_wl_dir_type[count] = Vector4(dir.x, dir.y, dir.z, float(entry["light_type"]))
			_wl_refract_depth[count] = Vector4(
				refract_dir.x,
				refract_dir.y,
				refract_dir.z,
				float(entry["penetration_depth"])
			)
			_wl_angles_curve[count] = Vector4(
				float(entry["cos_outer"]),
				float(entry["cos_inner"]),
				float(entry["depth_curve"]),
				float(entry["surface_strength"])
			)
			_wl_color_energy[count] = Vector4(col.r, col.g, col.b, float(entry["intensity"]))
			_wl_entry_radius[count] = Vector4(entry_pt.x, entry_pt.y, entry_pt.z, float(entry["entry_radius"]))
			count += 1

	_active_water_light_count = count

	if waves_node != null:
		waves_node.sync_water_lights(
			count,
			_wl_pos_range,
			_wl_dir_type,
			_wl_refract_depth,
			_wl_angles_curve,
			_wl_color_energy,
			_wl_entry_radius,
			water_level_y,
			_camera_underwater_blend
		)
	if seabed_node != null:
		seabed_node.sync_water_lights(
			count,
			_wl_pos_range,
			_wl_dir_type,
			_wl_refract_depth,
			_wl_angles_curve,
			_wl_color_energy,
			_wl_entry_radius,
			water_level_y,
			_camera_underwater_blend
		)
	if marine_snow != null:
		marine_snow.sync_water_lights(
			count,
			_wl_pos_range,
			_wl_dir_type,
			_wl_refract_depth,
			_wl_angles_curve,
			_wl_color_energy,
			_wl_entry_radius,
			water_level_y,
			_camera_underwater_blend
		)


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


func set_wave_variation_seed(seed_value: int) -> void:
	if waves_node != null:
		waves_node.set_wave_variation_seed(seed_value)


func get_wave_variation_factor(world_position: Vector3) -> float:
	if waves_node == null:
		return 1.0
	var factors: Vector2 = waves_node.get_wave_variation_factors(Vector2(world_position.x, world_position.z))
	return factors.x * 0.65 + factors.y * 0.35


func update_boat_water_mask(
	enabled: bool,
	boat_global_transform: Transform3D,
	cabin_center_local: Vector3,
	cabin_half_extents: Vector3,
	water_mask_enabled: bool,
	water_mask_shape_type: int,
	water_mask_inv_transform: Transform3D,
	water_mask_params: Vector4,
	water_mask_taper: Vector2,
	water_mask_planes: PackedVector4Array = PackedVector4Array()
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
			water_mask_taper,
			water_mask_planes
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
	set_wave_variation_seed(seed_value)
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
		return LocalizationManager.t("biomes.shallow")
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
