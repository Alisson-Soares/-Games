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
const MAX_BOW_TRAIL_POINTS: int = 36
const MAX_WATER_LIGHTS: int = 8
const MAX_MASK_PLANES: int = 24

@export_group("Wave Calm Zones")
@export_range(0.05, 1.0, 0.01) var coast_min_wave_scale: float = 0.28
@export var boat_calm_enabled: bool = true
@export var boat_calm_inner_radius: float = 4.5
@export var boat_calm_outer_radius: float = 16.0
@export_range(0.1, 1.0, 0.01) var boat_min_wave_scale: float = 0.58

@export_group("Wave Occurrence Variation")
@export var wave_variation_enabled: bool = true
@export_range(0.002, 0.08, 0.001) var wave_variation_scale: float = 0.018
@export var wave_variation_drift: Vector2 = Vector2(0.011, 0.007)
@export_range(0.1, 1.0, 0.01) var wave_variation_min: float = 0.42
@export_range(1.0, 1.8, 0.01) var wave_variation_max: float = 1.42
@export_range(0.5, 1.2, 0.01) var boat_max_variation_scale: float = 1.0
@export var wave_variation_seed: int = 47

@export_group("Bow Wave Wake")
@export var bow_wake_spread_speed: float = 2.05
@export var bow_wake_amplitude: float = 0.16

@export_group("Underwater Light Breakup")
@export_range(0.0, 1.5, 0.02) var underwater_light_wave_warp: float = 0.42:
	set(value):
		underwater_light_wave_warp = clampf(value, 0.0, 1.5)
		_sync_underwater_light_breakup_uniforms()
@export_range(0.0, 1.0, 0.02) var underwater_light_facet_contrast: float = 0.72:
	set(value):
		underwater_light_facet_contrast = clampf(value, 0.0, 1.0)
		_sync_underwater_light_breakup_uniforms()
@export_range(0.0, 1.0, 0.02) var underwater_light_noise_strength: float = 0.55:
	set(value):
		underwater_light_noise_strength = clampf(value, 0.0, 1.0)
		_sync_underwater_light_breakup_uniforms()
@export_range(0.2, 8.0, 0.05) var underwater_light_noise_scale: float = 1.65:
	set(value):
		underwater_light_noise_scale = clampf(value, 0.2, 8.0)
		_sync_underwater_light_breakup_uniforms()
@export_range(0.0, 3.0, 0.05) var underwater_light_noise_speed: float = 0.45:
	set(value):
		underwater_light_noise_speed = clampf(value, 0.0, 3.0)
		_sync_underwater_light_breakup_uniforms()

var wave_time: float = 0.0
var _shader_material: ShaderMaterial = null

var _boat_mask_enabled: bool = false
var _boat_inv_transform: Transform3D = Transform3D.IDENTITY
var _cabin_box_center: Vector3 = Vector3(-1.155, 0.937, 0.033)
var _cabin_box_half_extents: Vector3 = Vector3(1.186, 0.669, 0.780)

var _water_mask_enabled: bool = false
var _water_mask_shape_type: int = 0
var _water_mask_inv_transform: Transform3D = Transform3D.IDENTITY
var _water_mask_params: Vector4 = Vector4(2.821, 0.6815, 0.812, 0.0)
var _water_mask_taper: Vector2 = Vector2(0.0, 1.0)
var _water_mask_planes: PackedVector4Array = PackedVector4Array()
var _water_mask_plane_count: int = 0

var _calm_zones: Array[Vector4] = []
var _boat_calm_center: Vector2 = Vector2.ZERO
var _bow_trail: Array[Dictionary] = []
var _bow_trail_active: bool = false
var _last_synced_bow_trail_count: int = -1
var _water_lights_initialized: bool = false
var _wave_variation_seed_offset: Vector4 = Vector4(13.7, -27.4, -41.2, 19.8)
var _celestial_sun_dir: Vector3 = Vector3(0.0, 0.5, -0.866)
var _celestial_moon_dir: Vector3 = Vector3(0.0, 0.5, 0.866)
var _surface_solar_color: Color = Color(0.89, 0.93, 0.98, 1.0)
var _surface_solar_horizon_color: Color = Color(0.40, 0.50, 0.59, 1.0)
var _surface_solar_intensity: float = 0.85
var _surface_moon_color: Color = Color(0.58, 0.72, 0.92, 1.0)
var _surface_moon_intensity: float = 0.0
var _surface_rain_weight: float = 0.0


func _ready() -> void:
	process_physics_priority = -20
	_shader_material = _get_ocean_material()
	set_wave_variation_seed(wave_variation_seed)
	sync_shader_parameters()


func _physics_process(delta: float) -> void:
	wave_time += delta
	if _shader_material != null:
		_shader_material.set_shader_parameter(&"wave_time", wave_time)
	if not _bow_trail.is_empty():
		var kept: Array[Dictionary] = []
		var dropped_prev: bool = false
		for pt: Dictionary in _bow_trail:
			var age: float = float(pt["age"]) + delta
			var max_life: float = float(pt["max_life"])
			if age < max_life:
				pt["age"] = age
				if dropped_prev and not kept.is_empty():
					kept[kept.size() - 1]["connected_to_next"] = 0.0
				kept.append(pt)
				dropped_prev = false
			else:
				dropped_prev = true
		if kept.size() == 1 and not _bow_trail_active:
			kept.clear()
		elif not kept.is_empty():
			kept[kept.size() - 1]["connected_to_next"] = 0.0
		_bow_trail = kept
		_sync_bow_trail_uniforms()
	elif _last_synced_bow_trail_count != 0:
		_sync_bow_trail_uniforms()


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
	_sync_wave_variation_uniforms()
	_sync_bow_trail_uniforms()
	_sync_underwater_light_breakup_uniforms()
	_apply_celestial_surface_uniforms()
	if not _water_lights_initialized:
		_sync_empty_water_lights()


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
	_celestial_sun_dir = sun_dir
	_celestial_moon_dir = moon_dir.normalized() if moon_dir.length_squared() > 0.0001 else (-sun_dir).normalized()
	_surface_solar_color = solar_color
	_surface_solar_horizon_color = solar_horizon_color
	_surface_solar_intensity = maxf(solar_intensity, 0.0)
	_surface_moon_color = moon_color
	_surface_moon_intensity = maxf(moon_intensity, 0.0)
	_surface_rain_weight = clampf(rain_weight, 0.0, 1.0)
	_apply_celestial_surface_uniforms()


func _apply_celestial_surface_uniforms() -> void:
	if _shader_material == null:
		_shader_material = _get_ocean_material()
	if _shader_material == null:
		return
	_shader_material.set_shader_parameter(&"solar_dir", _celestial_sun_dir)
	_shader_material.set_shader_parameter(&"lunar_dir", _celestial_moon_dir)
	_shader_material.set_shader_parameter(&"surface_solar_color", _surface_solar_color)
	_shader_material.set_shader_parameter(&"surface_solar_horizon_color", _surface_solar_horizon_color)
	_shader_material.set_shader_parameter(&"surface_solar_intensity", _surface_solar_intensity)
	_shader_material.set_shader_parameter(&"surface_moon_color", _surface_moon_color)
	_shader_material.set_shader_parameter(&"surface_moon_intensity", _surface_moon_intensity)
	_shader_material.set_shader_parameter(&"surface_rain_weight", _surface_rain_weight)


func _sync_underwater_light_breakup_uniforms() -> void:
	if _shader_material == null:
		_shader_material = _get_ocean_material()
	if _shader_material == null:
		return
	_shader_material.set_shader_parameter(&"underwater_light_wave_warp", underwater_light_wave_warp)
	_shader_material.set_shader_parameter(&"underwater_light_facet_contrast", underwater_light_facet_contrast)
	_shader_material.set_shader_parameter(&"underwater_light_noise_strength", underwater_light_noise_strength)
	_shader_material.set_shader_parameter(&"underwater_light_noise_scale", underwater_light_noise_scale)
	_shader_material.set_shader_parameter(&"underwater_light_noise_speed", underwater_light_noise_speed)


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
	_boat_mask_enabled = enabled
	_boat_inv_transform = boat_global_transform.affine_inverse()
	_cabin_box_center = cabin_center_local
	_cabin_box_half_extents = cabin_half_extents
	_water_mask_enabled = water_mask_enabled
	_water_mask_shape_type = water_mask_shape_type
	_water_mask_inv_transform = water_mask_inv_transform
	_water_mask_params = water_mask_params
	_water_mask_taper = water_mask_taper
	_water_mask_plane_count = mini(water_mask_planes.size(), MAX_MASK_PLANES)
	_water_mask_planes.resize(MAX_MASK_PLANES)
	for i: int in range(_water_mask_plane_count):
		_water_mask_planes[i] = water_mask_planes[i]
	_boat_calm_center = Vector2(boat_global_transform.origin.x, boat_global_transform.origin.z)
	_sync_boat_mask_uniforms()


func update_bow_wake_trail(
	active: bool,
	world_pos: Vector3,
	bow_half_width: float,
	strength: float,
	segment_spacing: float = 1.2,
	max_life: float = 3.0
) -> void:
	if active:
		var head_xz := Vector2(world_pos.x, world_pos.z)
		var spacing: float = maxf(segment_spacing, 0.35)
		var life: float = maxf(max_life, 0.4)
		var hw: float = maxf(bow_half_width, 0.25)
		var str_clamped: float = clampf(strength, 0.0, 1.0)

		if not _bow_trail_active:
			_bow_trail_active = true
			# Âncora desconectada evita emenda com qualquer rastro antigo ainda se dissipando.
			_bow_trail.insert(0, {
				"pos": head_xz,
				"age": 0.0,
				"strength": str_clamped,
				"half_width": hw,
				"max_life": life,
				"connected_to_next": 0.0,
			})
			_bow_trail.insert(0, {
				"pos": head_xz,
				"age": 0.0,
				"strength": str_clamped,
				"half_width": hw,
				"max_life": life,
				"connected_to_next": 1.0,
			})
		else:
			if _bow_trail.size() < 2:
				_bow_trail.insert(0, {
					"pos": head_xz,
					"age": 0.0,
					"strength": str_clamped,
					"half_width": hw,
					"max_life": life,
					"connected_to_next": 0.0,
				})
			var head: Dictionary = _bow_trail[0]
			head["pos"] = head_xz
			head["age"] = 0.0
			head["strength"] = str_clamped
			head["half_width"] = hw
			head["max_life"] = life
			head["connected_to_next"] = 1.0
			_bow_trail[0] = head

			var anchor_pos: Vector2 = _bow_trail[1]["pos"] as Vector2
			if head_xz.distance_to(anchor_pos) >= spacing:
				_bow_trail.insert(1, {
					"pos": head_xz,
					"age": 0.0,
					"strength": str_clamped,
					"half_width": hw,
					"max_life": life,
					"connected_to_next": 1.0,
				})

		while _bow_trail.size() > MAX_BOW_TRAIL_POINTS:
			_bow_trail.pop_back()
		if not _bow_trail.is_empty():
			_bow_trail[_bow_trail.size() - 1]["connected_to_next"] = 0.0
	else:
		_bow_trail_active = false

	_sync_bow_trail_uniforms()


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


func set_wave_variation_seed(seed_value: int) -> void:
	wave_variation_seed = seed_value
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_value) ^ 0x5A17E47
	_wave_variation_seed_offset = Vector4(
		rng.randf_range(-180.0, 180.0),
		rng.randf_range(-180.0, 180.0),
		rng.randf_range(-180.0, 180.0),
		rng.randf_range(-180.0, 180.0)
	)
	_sync_wave_variation_uniforms()


func _get_coast_calm_factor(xz: Vector2) -> float:
	var factor: float = 1.0
	for zone: Vector4 in _calm_zones:
		var d: float = xz.distance_to(Vector2(zone.x, zone.y))
		var t: float = smoothstep(zone.z, maxf(zone.w, zone.z + 0.01), d)
		factor = minf(factor, lerpf(coast_min_wave_scale, 1.0, t))
	return factor


func _get_boat_calm_proximity(xz: Vector2) -> float:
	if not _boat_mask_enabled or not boat_calm_enabled:
		return 0.0
	var db: float = xz.distance_to(_boat_calm_center)
	var tb: float = smoothstep(
		boat_calm_inner_radius,
		maxf(boat_calm_outer_radius, boat_calm_inner_radius + 0.01),
		db
	)
	return 1.0 - tb


func get_wave_calm_factor(xz: Vector2) -> float:
	var factor: float = _get_coast_calm_factor(xz)
	if _boat_mask_enabled and boat_calm_enabled:
		var boat_prox: float = _get_boat_calm_proximity(xz)
		factor = minf(factor, lerpf(1.0, boat_min_wave_scale, boat_prox))
	return factor


func get_wave_variation_factors(xz: Vector2, at_time: float = -1.0) -> Vector2:
	if not wave_variation_enabled:
		return Vector2.ONE
	var t: float = wave_time if at_time < 0.0 else at_time
	var s: float = maxf(wave_variation_scale, 0.0005)
	var p1 := Vector2(
		xz.x * s + wave_variation_drift.x * t + _wave_variation_seed_offset.x,
		xz.y * s + wave_variation_drift.y * t + _wave_variation_seed_offset.y
	)
	var p2 := Vector2(
		xz.x * (s * 2.15) - wave_variation_drift.x * (t * 1.45) + _wave_variation_seed_offset.z,
		xz.y * (s * 2.15) - wave_variation_drift.y * (t * 1.45) + _wave_variation_seed_offset.w
	)
	var n1: float = _wave_value_noise(p1)
	var n2: float = _wave_value_noise(p2)
	var swell_mod: float = lerpf(
		wave_variation_min,
		wave_variation_max,
		smoothstep(0.18, 0.84, n1 * 0.68 + n2 * 0.32)
	)
	var chop_mod: float = lerpf(
		wave_variation_min * 0.72,
		wave_variation_max * 1.12,
		smoothstep(0.20, 0.82, n1 * 0.55 + n2 * 0.45)
	)

	var boat_prox: float = _get_boat_calm_proximity(xz)
	if boat_prox > 0.001:
		swell_mod = lerpf(swell_mod, minf(swell_mod, boat_max_variation_scale), boat_prox)
		chop_mod = lerpf(chop_mod, minf(chop_mod, boat_max_variation_scale), boat_prox)

	var coast_factor: float = _get_coast_calm_factor(xz)
	var coast_t: float = smoothstep(coast_min_wave_scale, 1.0, coast_factor)
	swell_mod = lerpf(minf(swell_mod, 1.0), swell_mod, coast_t)
	chop_mod = lerpf(minf(chop_mod, 1.0), chop_mod, coast_t)

	return Vector2(swell_mod, chop_mod)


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
	if not _water_mask_enabled:
		return false
	var mask_local: Vector3 = _water_mask_inv_transform * world_position
	match _water_mask_shape_type:
		0:
			var hx: float = maxf(_water_mask_params.x, 0.001)
			var hy: float = maxf(_water_mask_params.y, 0.001)
			var hz: float = maxf(_water_mask_params.z, 0.001)
			if absf(mask_local.x) > hx or absf(mask_local.y) > hy:
				return false
			var local_hz: float = hz
			if _water_mask_taper.x > 0.001:
				var taper_len: float = maxf(2.0 * hx * _water_mask_taper.x, 0.001)
				var t: float = clampf((mask_local.x + hx) / taper_len, 0.0, 1.0)
				local_hz = lerpf(hz * clampf(_water_mask_taper.y, 0.0, 1.0), hz, t)
			return absf(mask_local.z) <= local_hz
		1:
			var r: float = maxf(_water_mask_params.x, 0.001)
			return mask_local.length_squared() <= r * r
		2:
			var r_cyl: float = maxf(_water_mask_params.x, 0.001)
			var half_h: float = maxf(_water_mask_params.y, 0.001)
			return (
				absf(mask_local.y) <= half_h
				and (mask_local.x * mask_local.x + mask_local.z * mask_local.z) <= r_cyl * r_cyl
			)
		3:
			var r_cap: float = maxf(_water_mask_params.x, 0.001)
			var seg_half_h: float = maxf(_water_mask_params.y, 0.0)
			var cy: float = clampf(mask_local.y, -seg_half_h, seg_half_h)
			var d: Vector3 = mask_local - Vector3(0.0, cy, 0.0)
			return d.length_squared() <= r_cap * r_cap
		4:
			if _water_mask_plane_count <= 0:
				return false
			for i: int in range(_water_mask_plane_count):
				var pl: Vector4 = _water_mask_planes[i]
				if pl.x * mask_local.x + pl.y * mask_local.y + pl.z * mask_local.z + pl.w > 0.0:
					return false
			return true
		_:
			return false


func is_point_blocked_by_boat(world_position: Vector3) -> bool:
	return is_point_inside_cabin(world_position) or is_point_inside_hull_cavity(world_position)


func get_wave_displacement_at_rest(rest_xz: Vector2, at_time: float = -1.0) -> Vector3:
	var t: float = wave_time if at_time < 0.0 else at_time
	var calm_factor: float = get_wave_calm_factor(rest_xz)
	var var_factors: Vector2 = get_wave_variation_factors(rest_xz, t)
	var swell_disp: Vector3 = _gerstner_offset(wave_1, rest_xz, t) + _gerstner_offset(wave_2, rest_xz, t)
	var chop_disp: Vector3 = _gerstner_offset(wave_3, rest_xz, t) + _gerstner_offset(wave_4, rest_xz, t)
	return (swell_disp * var_factors.x + chop_disp * var_factors.y) * calm_factor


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
	_shader_material.set_shader_parameter(&"cabin_box_center", _cabin_box_center)
	_shader_material.set_shader_parameter(&"cabin_box_half_extents", _cabin_box_half_extents)
	_shader_material.set_shader_parameter(&"water_mask_enabled", _boat_mask_enabled and _water_mask_enabled)
	_shader_material.set_shader_parameter(&"water_mask_shape_type", _water_mask_shape_type)
	_shader_material.set_shader_parameter(&"water_mask_inv_transform", _water_mask_inv_transform)
	_shader_material.set_shader_parameter(&"water_mask_params", _water_mask_params)
	_shader_material.set_shader_parameter(&"water_mask_taper", _water_mask_taper)
	if _water_mask_planes.size() != MAX_MASK_PLANES:
		_water_mask_planes.resize(MAX_MASK_PLANES)
	_shader_material.set_shader_parameter(&"water_mask_plane_count", _water_mask_plane_count)
	_shader_material.set_shader_parameter(&"water_mask_planes", _water_mask_planes)
	_shader_material.set_shader_parameter(&"boat_calm_enabled", _boat_mask_enabled and boat_calm_enabled)
	_shader_material.set_shader_parameter(&"boat_calm_center", _boat_calm_center)
	_shader_material.set_shader_parameter(&"boat_calm_inner_radius", boat_calm_inner_radius)
	_shader_material.set_shader_parameter(&"boat_calm_outer_radius", boat_calm_outer_radius)
	_shader_material.set_shader_parameter(&"boat_min_wave_scale", boat_min_wave_scale)


func _sync_bow_trail_uniforms() -> void:
	if _shader_material == null:
		_shader_material = _get_ocean_material()
	if _shader_material == null:
		return

	var count: int = mini(_bow_trail.size(), MAX_BOW_TRAIL_POINTS)
	if count == 0 and _last_synced_bow_trail_count == 0:
		return

	var packed_pos := PackedVector4Array()
	var packed_meta := PackedVector4Array()
	packed_pos.resize(MAX_BOW_TRAIL_POINTS)
	packed_meta.resize(MAX_BOW_TRAIL_POINTS)

	var min_x: float = INF
	var min_z: float = INF
	var max_x: float = -INF
	var max_z: float = -INF
	var max_hw: float = 0.25
	var max_age: float = 0.0

	for i: int in range(count):
		var pt: Dictionary = _bow_trail[i]
		var p: Vector2 = pt["pos"] as Vector2
		var age: float = float(pt["age"])
		var strength: float = float(pt["strength"])
		var hw: float = float(pt["half_width"])
		var max_life: float = float(pt["max_life"])
		var conn: float = float(pt["connected_to_next"])

		packed_pos[i] = Vector4(p.x, p.y, age, strength)
		packed_meta[i] = Vector4(hw, max_life, conn, 0.0)

		min_x = minf(min_x, p.x)
		min_z = minf(min_z, p.y)
		max_x = maxf(max_x, p.x)
		max_z = maxf(max_z, p.y)
		max_hw = maxf(max_hw, hw)
		max_age = maxf(max_age, age)

	var bounds := Vector4.ZERO
	if count >= 2:
		var pad: float = max_hw + bow_wake_spread_speed * pow(max_age, 0.88) + 4.5
		bounds = Vector4(min_x - pad, min_z - pad, max_x + pad, max_z + pad)

	_last_synced_bow_trail_count = count
	_shader_material.set_shader_parameter(&"bow_trail_count", count)
	_shader_material.set_shader_parameter(&"bow_trail_pos", packed_pos)
	_shader_material.set_shader_parameter(&"bow_trail_meta", packed_meta)
	_shader_material.set_shader_parameter(&"bow_trail_bounds", bounds)
	_shader_material.set_shader_parameter(&"bow_wake_spread_speed", bow_wake_spread_speed)
	_shader_material.set_shader_parameter(&"bow_wake_amplitude", bow_wake_amplitude)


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


func _sync_wave_variation_uniforms() -> void:
	if _shader_material == null:
		_shader_material = _get_ocean_material()
	if _shader_material == null:
		return
	_shader_material.set_shader_parameter(&"wave_variation_enabled", wave_variation_enabled)
	_shader_material.set_shader_parameter(&"wave_variation_scale", wave_variation_scale)
	_shader_material.set_shader_parameter(&"wave_variation_drift", wave_variation_drift)
	_shader_material.set_shader_parameter(&"wave_variation_min", wave_variation_min)
	_shader_material.set_shader_parameter(&"wave_variation_max", wave_variation_max)
	_shader_material.set_shader_parameter(&"boat_max_variation_scale", boat_max_variation_scale)
	_shader_material.set_shader_parameter(&"wave_variation_seed_offset", _wave_variation_seed_offset)


func _fractf(x: float) -> float:
	return x - floorf(x)


func _wave_hash21(p: Vector2) -> float:
	var p3_x: float = _fractf(p.x * 0.1031)
	var p3_y: float = _fractf(p.y * 0.1031)
	var p3_z: float = _fractf(p.x * 0.1031)
	var d: float = (
		p3_x * (p3_y + 33.33)
		+ p3_y * (p3_z + 33.33)
		+ p3_z * (p3_x + 33.33)
	)
	p3_x += d
	p3_y += d
	p3_z += d
	return _fractf((p3_x + p3_y) * p3_z)


func _wave_value_noise(p: Vector2) -> float:
	var ix: float = floorf(p.x)
	var iy: float = floorf(p.y)
	var fx: float = p.x - ix
	var fy: float = p.y - iy
	var ux: float = fx * fx * (3.0 - 2.0 * fx)
	var uy: float = fy * fy * (3.0 - 2.0 * fy)
	var a: float = _wave_hash21(Vector2(ix, iy))
	var b: float = _wave_hash21(Vector2(ix + 1.0, iy))
	var c: float = _wave_hash21(Vector2(ix, iy + 1.0))
	var d: float = _wave_hash21(Vector2(ix + 1.0, iy + 1.0))
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uy)


func sync_water_lights(
	count: int,
	pos_range: PackedVector4Array,
	dir_type: PackedVector4Array,
	refract_depth: PackedVector4Array,
	angles_curve: PackedVector4Array,
	color_energy: PackedVector4Array,
	entry_radius: PackedVector4Array,
	water_level_y: float,
	underwater_blend: float
) -> void:
	if _shader_material == null:
		_shader_material = _get_ocean_material()
	if _shader_material == null:
		return
	_water_lights_initialized = true
	_shader_material.set_shader_parameter(&"water_light_count", count)
	_shader_material.set_shader_parameter(&"water_light_pos_range", pos_range)
	_shader_material.set_shader_parameter(&"water_light_dir_type", dir_type)
	_shader_material.set_shader_parameter(&"water_light_refract_depth", refract_depth)
	_shader_material.set_shader_parameter(&"water_light_angles_curve", angles_curve)
	_shader_material.set_shader_parameter(&"water_light_color_energy", color_energy)
	_shader_material.set_shader_parameter(&"water_light_entry_radius", entry_radius)
	_shader_material.set_shader_parameter(&"water_level_y", water_level_y)
	_shader_material.set_shader_parameter(&"camera_underwater_blend", underwater_blend)


func _sync_empty_water_lights() -> void:
	var empty := PackedVector4Array()
	empty.resize(MAX_WATER_LIGHTS)
	sync_water_lights(0, empty, empty, empty, empty, empty, empty, 0.0, 0.0)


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
