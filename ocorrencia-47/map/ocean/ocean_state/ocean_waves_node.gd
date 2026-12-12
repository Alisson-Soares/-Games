class_name OceanWavesNode
extends Node
## Cálculo matemático das ondas Gerstner sincronizado entre CPU e GPU, incluindo máscara de casco/cabine.

@export var ocean_mesh_path: NodePath = NodePath("../../OceanMesh")
@export var wave_speed_scale: float = 1.0
@export var wave_amplitude_scale: float = 1.0

@export var wave_1: Vector4 = Vector4(1.0, 0.35, 0.16, 26.0)
@export var wave_2: Vector4 = Vector4(0.3, 0.95, 0.13, 17.0)
@export var wave_3: Vector4 = Vector4(-0.65, 0.75, 0.10, 11.0)
@export var wave_4: Vector4 = Vector4(0.85, -0.5, 0.08, 6.5)

const MAX_CALM_ZONES: int = 16

@export_group("Wave Calm Zones")
@export_range(0.05, 1.0, 0.01) var coast_min_wave_scale: float = 0.28
@export var boat_calm_enabled: bool = true
@export var boat_calm_inner_radius: float = 4.5
@export var boat_calm_outer_radius: float = 16.0
@export_range(0.1, 1.0, 0.01) var boat_min_wave_scale: float = 0.58

var wave_time: float = 0.0
var _shader_material: ShaderMaterial = null

var _boat_mask_enabled: bool = false
var _boat_inv_transform: Transform3D = Transform3D.IDENTITY
var _hull_bounds_min: Vector3 = Vector3(-2.677, -0.554, -0.680)
var _hull_bounds_max: Vector3 = Vector3(2.648, 0.550, 0.725)
var _hull_bow_taper_x: float = -2.088
var _hull_bow_tip_half_width: float = 0.085
var _cabin_box_center: Vector3 = Vector3(-1.545, 0.78, 0.025)
var _cabin_box_half_extents: Vector3 = Vector3(1.375, 0.65, 0.81)
var _calm_zones: Array[Vector4] = []
var _boat_calm_center: Vector2 = Vector2.ZERO


func _ready() -> void:
	process_physics_priority = -20
	_shader_material = _get_ocean_material()
	sync_shader_parameters()


func _physics_process(delta: float) -> void:
	wave_time += delta
	if _shader_material != null:
		_shader_material.set_shader_parameter(&"wave_time", wave_time)


func sync_shader_parameters() -> void:
	if _shader_material == null:
		_shader_material = _get_ocean_material()
	if _shader_material == null:
		return
	_shader_material.set_shader_parameter(&"wave_time", wave_time)
	_shader_material.set_shader_parameter(&"wave_speed_scale", wave_speed_scale)
	_shader_material.set_shader_parameter(&"wave_amplitude_scale", wave_amplitude_scale)
	_shader_material.set_shader_parameter(&"wave_1", wave_1)
	_shader_material.set_shader_parameter(&"wave_2", wave_2)
	_shader_material.set_shader_parameter(&"wave_3", wave_3)
	_shader_material.set_shader_parameter(&"wave_4", wave_4)
	_sync_boat_mask_uniforms()
	_sync_calm_zone_uniforms()


func update_boat_water_mask(
	enabled: bool,
	boat_global_transform: Transform3D,
	hull_min: Vector3,
	hull_max: Vector3,
	bow_taper_x: float,
	bow_tip_half_width: float,
	cabin_center_local: Vector3,
	cabin_half_extents: Vector3
) -> void:
	_boat_mask_enabled = enabled
	_boat_inv_transform = boat_global_transform.affine_inverse()
	_hull_bounds_min = hull_min
	_hull_bounds_max = hull_max
	_hull_bow_taper_x = bow_taper_x
	_hull_bow_tip_half_width = bow_tip_half_width
	_cabin_box_center = cabin_center_local
	_cabin_box_half_extents = cabin_half_extents
	_boat_calm_center = Vector2(boat_global_transform.origin.x, boat_global_transform.origin.z)
	_sync_boat_mask_uniforms()


func set_calm_zones(zones: Array[Vector4]) -> void:
	_calm_zones.clear()
	var limit: int = mini(zones.size(), MAX_CALM_ZONES)
	for i: int in range(limit):
		_calm_zones.append(zones[i])
	_sync_calm_zone_uniforms()


func add_calm_zone(world_pos: Vector3, inner_radius: float, outer_radius: float) -> void:
	if _calm_zones.size() >= MAX_CALM_ZONES:
		return
	var r_in: float = maxf(inner_radius, 0.5)
	var r_out: float = maxf(outer_radius, r_in + 0.5)
	_calm_zones.append(Vector4(world_pos.x, world_pos.z, r_in, r_out))
	_sync_calm_zone_uniforms()


func clear_calm_zones() -> void:
	_calm_zones.clear()
	_sync_calm_zone_uniforms()


func get_calm_zone_count() -> int:
	return _calm_zones.size()


func get_wave_calm_factor(xz: Vector2) -> float:
	var factor: float = 1.0
	for zone: Vector4 in _calm_zones:
		var d: float = xz.distance_to(Vector2(zone.x, zone.y))
		var t: float = smoothstep(zone.z, maxf(zone.w, zone.z + 0.01), d)
		factor = minf(factor, lerpf(coast_min_wave_scale, 1.0, t))
	if _boat_mask_enabled and boat_calm_enabled:
		var db: float = xz.distance_to(_boat_calm_center)
		var tb: float = smoothstep(
			boat_calm_inner_radius,
			maxf(boat_calm_outer_radius, boat_calm_inner_radius + 0.01),
			db
		)
		factor = minf(factor, lerpf(boat_min_wave_scale, 1.0, tb))
	return factor


func is_point_inside_cabin(world_position: Vector3) -> bool:
	if not _boat_mask_enabled:
		return false
	var local_pos: Vector3 = _boat_inv_transform * world_position
	var delta_vec: Vector3 = (local_pos - _cabin_box_center).abs()
	return (
		delta_vec.x <= _cabin_box_half_extents.x
		and delta_vec.y <= _cabin_box_half_extents.y
		and delta_vec.z <= _cabin_box_half_extents.z
	)


func is_point_inside_hull_cavity(world_position: Vector3) -> bool:
	if not _boat_mask_enabled:
		return false
	var local_pos: Vector3 = _boat_inv_transform * world_position
	if local_pos.x < _hull_bounds_min.x or local_pos.x > _hull_bounds_max.x:
		return false
	if local_pos.y < _hull_bounds_min.y - 1.5 or local_pos.y > _hull_bounds_max.y:
		return false

	var center_z: float = (_hull_bounds_min.z + _hull_bounds_max.z) * 0.5
	var full_half_w: float = (_hull_bounds_max.z - _hull_bounds_min.z) * 0.5
	var local_half_w: float = full_half_w
	if local_pos.x < _hull_bow_taper_x:
		var taper_span: float = maxf(_hull_bow_taper_x - _hull_bounds_min.x, 0.001)
		var t: float = clampf((local_pos.x - _hull_bounds_min.x) / taper_span, 0.0, 1.0)
		local_half_w = lerpf(_hull_bow_tip_half_width, full_half_w, t)

	return absf(local_pos.z - center_z) <= local_half_w


func is_point_blocked_by_boat(world_position: Vector3) -> bool:
	return is_point_inside_cabin(world_position) or is_point_inside_hull_cavity(world_position)


func get_wave_displacement_at_rest(rest_xz: Vector2, at_time: float = -1.0) -> Vector3:
	var t: float = wave_time if at_time < 0.0 else at_time
	var disp: Vector3 = _gerstner_offset(wave_1, rest_xz, t)
	disp += _gerstner_offset(wave_2, rest_xz, t)
	disp += _gerstner_offset(wave_3, rest_xz, t)
	disp += _gerstner_offset(wave_4, rest_xz, t)
	return disp * get_wave_calm_factor(rest_xz)


func get_wave_displacement(world_position: Vector3, at_time: float = -1.0) -> Vector3:
	var target_xz := Vector2(world_position.x, world_position.z)
	var sample_xz: Vector2 = target_xz
	var disp: Vector3 = Vector3.ZERO
	for _i in range(2):
		disp = get_wave_displacement_at_rest(sample_xz, at_time)
		sample_xz = target_xz - Vector2(disp.x, disp.z)
	return get_wave_displacement_at_rest(sample_xz, at_time)


func get_wave_height(world_position: Vector3, base_y: float = 0.0, at_time: float = -1.0) -> float:
	return base_y + get_wave_displacement(world_position, at_time).y


func get_wave_normal(world_position: Vector3, sample_step: float = 0.35, at_time: float = -1.0) -> Vector3:
	var step: float = maxf(sample_step, 0.05)
	var h_left: float = get_wave_height(world_position + Vector3(-step, 0.0, 0.0), 0.0, at_time)
	var h_right: float = get_wave_height(world_position + Vector3(step, 0.0, 0.0), 0.0, at_time)
	var h_back: float = get_wave_height(world_position + Vector3(0.0, 0.0, -step), 0.0, at_time)
	var h_front: float = get_wave_height(world_position + Vector3(0.0, 0.0, step), 0.0, at_time)
	var tangent_x := Vector3(2.0 * step, h_right - h_left, 0.0)
	var tangent_z := Vector3(0.0, h_front - h_back, 2.0 * step)
	return tangent_z.cross(tangent_x).normalized()


func _sync_boat_mask_uniforms() -> void:
	if _shader_material == null:
		_shader_material = _get_ocean_material()
	if _shader_material == null:
		return
	_shader_material.set_shader_parameter(&"boat_mask_enabled", _boat_mask_enabled)
	_shader_material.set_shader_parameter(&"boat_inv_transform", _boat_inv_transform)
	_shader_material.set_shader_parameter(&"hull_bounds_min", _hull_bounds_min)
	_shader_material.set_shader_parameter(&"hull_bounds_max", _hull_bounds_max)
	_shader_material.set_shader_parameter(&"hull_bow_taper_x", _hull_bow_taper_x)
	_shader_material.set_shader_parameter(&"hull_bow_tip_half_width", _hull_bow_tip_half_width)
	_shader_material.set_shader_parameter(&"cabin_box_center", _cabin_box_center)
	_shader_material.set_shader_parameter(&"cabin_box_half_extents", _cabin_box_half_extents)
	_shader_material.set_shader_parameter(&"boat_calm_enabled", _boat_mask_enabled and boat_calm_enabled)
	_shader_material.set_shader_parameter(&"boat_calm_center", _boat_calm_center)
	_shader_material.set_shader_parameter(&"boat_calm_inner_radius", boat_calm_inner_radius)
	_shader_material.set_shader_parameter(&"boat_calm_outer_radius", boat_calm_outer_radius)
	_shader_material.set_shader_parameter(&"boat_min_wave_scale", boat_min_wave_scale)


func _sync_calm_zone_uniforms() -> void:
	if _shader_material == null:
		_shader_material = _get_ocean_material()
	if _shader_material == null:
		return
	var packed := PackedVector4Array()
	packed.resize(MAX_CALM_ZONES)
	for i: int in range(mini(_calm_zones.size(), MAX_CALM_ZONES)):
		packed[i] = _calm_zones[i]
	_shader_material.set_shader_parameter(&"calm_zone_count", _calm_zones.size())
	_shader_material.set_shader_parameter(&"calm_zones", packed)
	_shader_material.set_shader_parameter(&"coast_min_wave_scale", coast_min_wave_scale)


func _gerstner_offset(wave: Vector4, xz: Vector2, t: float) -> Vector3:
	var k: float = TAU / maxf(wave.w, 0.001)
	var c: float = sqrt(9.8 / k) * wave_speed_scale
	var dir := Vector2(wave.x, wave.y)
	var dir_len: float = dir.length()
	if dir_len <= 0.0001:
		return Vector3.ZERO
	dir /= dir_len
	var f: float = k * (dir.dot(xz) - c * t)
	var a: float = (wave.z / k) * wave_amplitude_scale
	return Vector3(dir.x * a * cos(f), a * sin(f), dir.y * a * cos(f))


func _get_ocean_material() -> ShaderMaterial:
	var mesh_instance: MeshInstance3D = get_node_or_null(ocean_mesh_path) as MeshInstance3D
	if mesh_instance == null:
		return null
	if mesh_instance.material_override is ShaderMaterial:
		return mesh_instance.material_override as ShaderMaterial
	var override_mat: Material = mesh_instance.get_surface_override_material(0)
	if override_mat is ShaderMaterial:
		return override_mat as ShaderMaterial
	if mesh_instance.mesh != null:
		var surface_mat: Material = mesh_instance.mesh.surface_get_material(0)
		if surface_mat is ShaderMaterial:
			return surface_mat as ShaderMaterial
	return null
