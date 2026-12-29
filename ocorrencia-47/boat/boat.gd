class_name Boat
extends Node3D
## Embarcação de resgate modular: flutuação nas ondas, propulsão, piloto automático e máscara de água.

const MPS_TO_KMH: float = 3.6
const PANEL_BUTTON_COLLISION_LAYER: int = 1 << 7
const PANEL_INSTRUMENTS_SCRIPT := preload("res://boat/boat_panel_instruments.gd")
const RADAR_CONTROLLER_SCRIPT := preload("res://boat/boat_radar_controller.gd")

@export var ocean: Ocean = null
@export var waterline_offset: float = 0.18
@export var heave_smoothing: float = 6.0
@export var tilt_smoothing: float = 4.5
@export var tilt_response: float = 0.85
@export var max_tilt_degrees: float = 22.0

@export_group("Propulsion")
@export var max_forward_speed: float = 11.5
@export var max_reverse_speed: float = 3.5
@export var acceleration: float = 4.5
@export var turn_speed_radians: float = 0.9

@export_group("Bow Wave & Planing")
@export var bow_split_speed_kmh: float = 30.0
@export var bow_split_ramp_kmh: float = 10.0
@export_range(0.0, 0.85, 0.01) var bow_wave_tilt_reduction: float = 0.45
@export_range(0.0, 0.75, 0.01) var bow_wave_heave_reduction: float = 0.22
@export var bow_split_blend_speed: float = 3.5

@export_group("Navigation Safety")
@export var min_navigable_depth: float = 1.8
@export var operational_boundary_margin: float = 8.0

@export_group("Lights & Beacon")
@export var headlight_enabled: bool = true:
	set(value):
		headlight_enabled = value
		_apply_light_states()
@export var siren_enabled: bool = true:
	set(value):
		siren_enabled = value
		_apply_light_states()
@export var farol_pitch_degrees: float = -7.0
@export var siren_rotation_speed: float = 4.2
@export var siren_pulse_speed: float = 5.5
@export var siren_omni_min_energy: float = 0.9
@export var siren_omni_max_energy: float = 2.4

@onready var visual_root: Node3D = $VisualRoot as Node3D
@onready var visual_pivot: Node3D = get_node_or_null(NodePath("VisualRoot/BoatVisualPivot")) as Node3D
@onready var motion_animator: BoatMotionAnimator = get_node_or_null(NodePath("BoatMotionAnimator")) as BoatMotionAnimator
@onready var collision_body: BoatCollisionRig = $CollisionBody as BoatCollisionRig
@onready var cabin_collision: StaticBody3D = get_node_or_null(NodePath("CabinCollision")) as StaticBody3D
@onready var water_mask_volume: BoatWaterMask = $WaterMaskVolume as BoatWaterMask
@onready var bow_wave_area: BoatBowWave = $BowWaveArea as BoatBowWave
@onready var buoyancy_points: Node3D = $BuoyancyPoints as Node3D
@onready var bow_point: Marker3D = $BuoyancyPoints/BowPoint as Marker3D
@onready var stern_point: Marker3D = $BuoyancyPoints/SternPoint as Marker3D
@onready var port_point: Marker3D = $BuoyancyPoints/PortPoint as Marker3D
@onready var starboard_point: Marker3D = $BuoyancyPoints/StarboardPoint as Marker3D
@onready var cabin_marker: Node3D = $MountPoints/Cabin as Node3D
@onready var control_panel_marker: Node3D = $MountPoints/ControlPanel as Node3D
@onready var ladder_marker: Node3D = $MountPoints/Ladder as Node3D
@onready var tether_reel: TetherReel = $MountPoints/TetherReel as TetherReel
@onready var lights_root: Node3D = $MountPoints/Lights as Node3D
@onready var deck_lantern: OmniLight3D = get_node_or_null(NodePath("MountPoints/Lights/DeckLantern")) as OmniLight3D
@onready var farol_water_influence: WaterLightInfluence = get_node_or_null(NodePath("MountPoints/Lights/WaterLightInfluence")) as WaterLightInfluence
@onready var farol_light: SpotLight3D = _resolve_farol_light()
@onready var sirene_light: SireneLight = get_node_or_null(NodePath("MountPoints/Lights/SireneLight")) as SireneLight
@onready var sirene_omni: OmniLight3D = get_node_or_null(NodePath("MountPoints/Lights/SireneLight/SireneOmni")) as OmniLight3D
@onready var sirene_beacon_spot: SpotLight3D = get_node_or_null(NodePath("MountPoints/Lights/SireneLight/SireneBeaconSpot")) as SpotLight3D

var autopilot_enabled: bool = false:
	set(value):
		autopilot_enabled = value
		_sync_panel_instruments_power()
var autopilot_target_speed: float = 0.0
var current_forward_speed: float = 0.0

var _pilot_throttle: float = 0.0
var _pilot_steer: float = 0.0
var _bow_split_intensity: float = 0.0
var _last_frame_delta_position: Vector3 = Vector3.ZERO
var _last_frame_delta_yaw: float = 0.0
var _previous_global_transform: Transform3D = Transform3D.IDENTITY
var _previous_yaw: float = 0.0
var _model_parts_cache: Dictionary = {}
var _farol_lens_material: BaseMaterial3D = null
var _sirene_dome_material: BaseMaterial3D = null
var _panel_buttons_root: Node3D = null
var _farol_button_area: Area3D = null
var _sirene_button_area: Area3D = null
var _panel_instruments: BoatPanelInstruments = null
var _radar_controller: BoatRadarController = null
var _is_player_piloting: bool = false
var _visual_pivot_rest_transform: Transform3D = Transform3D.IDENTITY
var _tether_reel_rest_transform: Transform3D = Transform3D.IDENTITY

var _installed_light_upgrades: Dictionary = {}
var _dredge_target_roll: float = 0.0
var _dredge_target_pitch: float = 0.0
var _dredge_target_heave: float = 0.0
var _dredge_target_yaw_rate: float = 0.0
var _dredge_roll: float = 0.0
var _dredge_pitch: float = 0.0
var _dredge_heave: float = 0.0
var _external_weight_speed_multiplier: float = 1.0


func _ready() -> void:
	add_to_group(&"boat")
	process_physics_priority = -10
	if visual_pivot != null:
		_visual_pivot_rest_transform = visual_pivot.transform
	if tether_reel != null:
		_tether_reel_rest_transform = tether_reel.transform
	_sync_boat_structure_from_visual(true)
	if motion_animator != null and motion_animator.has_method(&"rebind_visual_rig"):
		motion_animator.rebind_visual_rig()
	if ocean == null:
		ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean
	snap_to_ocean_surface()
	_previous_global_transform = global_transform
	_previous_yaw = rotation.y


func _physics_process(delta: float) -> void:
	_previous_global_transform = global_transform
	_previous_yaw = rotation.y

	_update_propulsion(delta)
	_update_bow_split_intensity(delta)
	_update_buoyancy(delta)
	_update_bow_wake_emission()
	_sync_ocean_water_mask()

	_last_frame_delta_position = global_position - _previous_global_transform.origin
	_last_frame_delta_yaw = wrapf(rotation.y - _previous_yaw, -PI, PI)


func snap_to_ocean_surface() -> void:
	if ocean == null:
		ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean
	if ocean == null:
		return
	if bow_point == null or stern_point == null or port_point == null or starboard_point == null:
		return

	var target: Dictionary = _sample_buoyancy_target()
	global_position.y = target["y"] as float
	rotation.x = target["rot_x"] as float
	rotation.z = target["rot_z"] as float
	_previous_global_transform = global_transform
	_previous_yaw = rotation.y
	_sync_ocean_water_mask()


func _update_propulsion(delta: float) -> void:
	var eff_fwd_max: float = max_forward_speed * _external_weight_speed_multiplier
	var eff_rev_max: float = max_reverse_speed * _external_weight_speed_multiplier
	var target_speed: float = 0.0
	if autopilot_enabled:
		target_speed = minf(autopilot_target_speed, eff_fwd_max)
		if not is_zero_approx(_pilot_throttle):
			target_speed = _pilot_throttle * (eff_fwd_max if _pilot_throttle > 0.0 else eff_rev_max)
	else:
		if _pilot_throttle >= 0.0:
			target_speed = _pilot_throttle * eff_fwd_max
		else:
			target_speed = _pilot_throttle * eff_rev_max

	current_forward_speed = move_toward(current_forward_speed, target_speed, acceleration * delta)

	if not is_zero_approx(_pilot_steer):
		var steer_factor: float = clampf(absf(current_forward_speed) / 2.0, 0.35, 1.0)
		rotation.y += _pilot_steer * turn_speed_radians * steer_factor * delta

	if not is_zero_approx(current_forward_speed):
		var forward_dir: Vector3 = -global_transform.basis.x
		forward_dir.y = 0.0
		if forward_dir.length_squared() > 0.0001:
			forward_dir = forward_dir.normalized()
			var delta_move: Vector3 = forward_dir * current_forward_speed * delta
			delta_move = _constrain_boat_navigation(delta_move)
			global_position += delta_move


func _constrain_boat_navigation(delta_move: Vector3) -> Vector3:
	if ocean == null or not ocean.has_method(&"get_seabed_height"):
		return delta_move

	var constrained: Vector3 = delta_move
	var proposed: Vector3 = global_position + constrained

	# 1. Contenção suave no núcleo operacional delimitado.
	var max_r: float = maxf(ocean.get_operational_radius() - operational_boundary_margin, 40.0)
	var cur_xz := Vector2(global_position.x, global_position.z)
	var radial_xz := Vector2(proposed.x, proposed.z)
	var r_len: float = radial_xz.length()
	if r_len > max_r and r_len > 0.001:
		var out_dir := radial_xz / r_len
		var move_2d := Vector2(constrained.x, constrained.z)
		if cur_xz.length() <= max_r:
			move_2d -= out_dir * (r_len - max_r)
		else:
			var out_comp: float = move_2d.dot(out_dir)
			if out_comp > 0.0:
				move_2d -= out_dir * out_comp
		constrained.x = move_2d.x
		constrained.z = move_2d.y
		current_forward_speed *= 0.85

	# 2. Proteção contra encalhe em ilhas e baixios muito rasos (deslizamento pela encosta).
	var move_xz := Vector2(constrained.x, constrained.z)
	if move_xz.length_squared() <= 0.000001:
		return constrained

	var lead_dist: float = maxf(get_hull_aabb_local().size.x * 0.45, 1.5)
	var probe_dir: Vector2 = move_xz.normalized()
	var center_pos := Vector3(global_position.x + constrained.x, 0.0, global_position.z + constrained.z)
	var lead_pos := Vector3(center_pos.x + probe_dir.x * lead_dist, 0.0, center_pos.z + probe_dir.y * lead_dist)
	var h_center: float = ocean.get_seabed_height(center_pos)
	var h_lead: float = ocean.get_seabed_height(lead_pos)

	var hit_pos: Vector3 = lead_pos if h_lead >= h_center else center_pos
	var hit_h: float = maxf(h_center, h_lead)
	if hit_h > -min_navigable_depth:
		var step: float = 1.5
		var hx0: float = ocean.get_seabed_height(hit_pos + Vector3(-step, 0.0, 0.0))
		var hx1: float = ocean.get_seabed_height(hit_pos + Vector3(step, 0.0, 0.0))
		var hz0: float = ocean.get_seabed_height(hit_pos + Vector3(0.0, 0.0, -step))
		var hz1: float = ocean.get_seabed_height(hit_pos + Vector3(0.0, 0.0, step))
		var uphill := Vector2(hx1 - hx0, hz1 - hz0)
		if uphill.length_squared() > 0.0001:
			uphill = uphill.normalized()
			var into_slope: float = move_xz.dot(uphill)
			if into_slope > 0.0:
				move_xz -= uphill * into_slope
				constrained.x = move_xz.x
				constrained.z = move_xz.y
				current_forward_speed *= 0.72

	return constrained


func _update_bow_split_intensity(delta: float) -> void:
	var target_intensity: float = 0.0
	var speed_kmh: float = get_forward_speed_kmh()
	var threshold_kmh: float = maxf(bow_split_speed_kmh, 0.0)
	if ocean != null and bow_wave_area != null and speed_kmh > threshold_kmh:
		var contact: float = bow_wave_area.get_water_contact_factor(ocean)
		if contact > 0.0:
			var excess_kmh: float = speed_kmh - threshold_kmh
			var ramp: float = maxf(bow_split_ramp_kmh, 0.5)
			var speed_factor: float = clampf(0.35 + 0.65 * (excess_kmh / ramp), 0.0, 1.0)
			target_intensity = speed_factor * contact

	var blend_alpha: float = 1.0 - exp(-maxf(bow_split_blend_speed, 0.1) * delta)
	_bow_split_intensity = lerpf(_bow_split_intensity, target_intensity, blend_alpha)
	if _bow_split_intensity < 0.001 and target_intensity <= 0.0:
		_bow_split_intensity = 0.0


func _update_bow_wake_emission() -> void:
	if bow_wave_area != null:
		bow_wave_area.update_bow_wake(ocean, _bow_split_intensity)


func _update_buoyancy(delta: float) -> void:
	if ocean == null:
		ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean
	if ocean == null:
		return
	if bow_point == null or stern_point == null or port_point == null or starboard_point == null:
		return

	var target: Dictionary = _sample_buoyancy_target()
	var wave_base_y: float = ocean.global_position.y + waterline_offset
	var heave_scale: float = 1.0 - clampf(bow_wave_heave_reduction, 0.0, 0.95) * _bow_split_intensity
	var tilt_scale: float = 1.0 - clampf(bow_wave_tilt_reduction, 0.0, 0.95) * _bow_split_intensity

	var target_y: float = lerpf(wave_base_y, target["y"] as float, heave_scale)
	var target_rot_x: float = (target["rot_x"] as float) * tilt_scale
	var target_rot_z: float = (target["rot_z"] as float) * tilt_scale

	var smooth_scale: float = lerpf(1.0, 0.74, _bow_split_intensity)
	var heave_alpha: float = 1.0 - exp(-heave_smoothing * smooth_scale * delta)
	var tilt_alpha: float = 1.0 - exp(-tilt_smoothing * smooth_scale * delta)

	var dredge_alpha: float = 1.0 - exp(-4.0 * delta)
	_dredge_roll = lerpf(_dredge_roll, _dredge_target_roll, dredge_alpha)
	_dredge_pitch = lerpf(_dredge_pitch, _dredge_target_pitch, dredge_alpha)
	_dredge_heave = lerpf(_dredge_heave, _dredge_target_heave, dredge_alpha)

	var max_tilt_rad: float = deg_to_rad(max_tilt_degrees)
	target_y += _dredge_heave
	target_rot_x = clampf(target_rot_x + _dredge_roll, -max_tilt_rad, max_tilt_rad)
	target_rot_z = clampf(target_rot_z + _dredge_pitch, -max_tilt_rad, max_tilt_rad)

	if absf(_dredge_target_yaw_rate) > 0.0005 and is_zero_approx(_pilot_steer):
		rotation.y += _dredge_target_yaw_rate * delta

	global_position.y = lerpf(global_position.y, target_y, heave_alpha)
	rotation.x = lerp_angle(rotation.x, target_rot_x, tilt_alpha)
	rotation.z = lerp_angle(rotation.z, target_rot_z, tilt_alpha)


func set_dredge_load_reaction(
	roll_rad: float,
	pitch_rad: float,
	heave_offset: float,
	yaw_rate_rad: float
) -> void:
	_dredge_target_roll = clampf(roll_rad, -0.18, 0.18)
	_dredge_target_pitch = clampf(pitch_rad, -0.11, 0.11)
	_dredge_target_heave = clampf(heave_offset, -0.12, 0.04)
	_dredge_target_yaw_rate = clampf(yaw_rate_rad, -0.35, 0.35)


func clear_dredge_load_reaction() -> void:
	_dredge_target_roll = 0.0
	_dredge_target_pitch = 0.0
	_dredge_target_heave = 0.0
	_dredge_target_yaw_rate = 0.0


func set_external_weight_speed_multiplier(mult: float) -> void:
	_external_weight_speed_multiplier = clampf(mult, 0.45, 1.0)


func get_external_weight_speed_multiplier() -> float:
	return _external_weight_speed_multiplier


func _sample_buoyancy_target() -> Dictionary:
	var yaw_basis := Basis(Vector3.UP, rotation.y)
	var base_xz := Vector3(global_position.x, 0.0, global_position.z)

	var h_bow: float = ocean.get_wave_height(base_xz + yaw_basis * bow_point.position)
	var h_stern: float = ocean.get_wave_height(base_xz + yaw_basis * stern_point.position)
	var h_port: float = ocean.get_wave_height(base_xz + yaw_basis * port_point.position)
	var h_starboard: float = ocean.get_wave_height(base_xz + yaw_basis * starboard_point.position)
	var h_center: float = ocean.get_wave_height(base_xz)

	var avg_4: float = (h_bow + h_stern + h_port + h_starboard) * 0.25
	var effective_wave_y: float = maxf(avg_4, avg_4 * 0.4 + h_center * 0.6)
	var target_y: float = effective_wave_y + waterline_offset

	var dist_x: float = maxf(absf(stern_point.position.x - bow_point.position.x), 0.1)
	var dist_z: float = maxf(absf(starboard_point.position.z - port_point.position.z), 0.1)
	var max_tilt_rad: float = deg_to_rad(max_tilt_degrees)

	var target_rot_z: float = clampf(atan((h_stern - h_bow) / dist_x) * tilt_response, -max_tilt_rad, max_tilt_rad)
	var target_rot_x: float = clampf(atan((h_port - h_starboard) / dist_z) * tilt_response, -max_tilt_rad, max_tilt_rad)

	return {
		"y": target_y,
		"rot_x": target_rot_x,
		"rot_z": target_rot_z,
	}


func get_forward_speed_kmh() -> float:
	return maxf(current_forward_speed, 0.0) * MPS_TO_KMH


func get_bow_split_speed_mps() -> float:
	return maxf(bow_split_speed_kmh, 0.0) / MPS_TO_KMH


func get_bow_split_intensity() -> float:
	return _bow_split_intensity


func _sync_ocean_water_mask() -> void:
	if ocean == null:
		return
	var cabin_box: Dictionary = get_cabin_box_local()
	var mask_data: Dictionary = (
		water_mask_volume.get_shader_mask_data()
		if water_mask_volume != null
		else {
			"enabled": false,
			"shape_type": -1,
			"inv_transform": Transform3D.IDENTITY,
			"params": Vector4.ZERO,
			"taper": Vector2.ZERO,
			"planes": PackedVector4Array(),
		}
	)
	ocean.update_boat_water_mask(
		true,
		global_transform,
		cabin_box["center"] as Vector3,
		cabin_box["half_extents"] as Vector3,
		bool(mask_data["enabled"]),
		int(mask_data["shape_type"]),
		mask_data["inv_transform"] as Transform3D,
		mask_data["params"] as Vector4,
		mask_data["taper"] as Vector2,
		mask_data.get("planes", PackedVector4Array()) as PackedVector4Array
	)


func get_cabin_box_local() -> Dictionary:
	var cabin_aabb: AABB = get_cabin_aabb_local()
	if cabin_aabb.size.length_squared() > 0.0001:
		# Mantém a cabine impermeável sem invadir a proa afunilada (-X) nem ultrapassar o costado.
		var inset_x_bow: float = cabin_aabb.size.x * 0.15
		var inset_z: float = minf(0.04, cabin_aabb.size.z * 0.08)
		var min_pt := Vector3(
			cabin_aabb.position.x + inset_x_bow,
			cabin_aabb.position.y,
			cabin_aabb.position.z + inset_z
		)
		var max_pt := Vector3(
			cabin_aabb.end.x,
			cabin_aabb.end.y,
			cabin_aabb.end.z - inset_z
		)
		if max_pt.x > min_pt.x and max_pt.y > min_pt.y and max_pt.z > min_pt.z:
			var clamped_aabb := AABB(min_pt, max_pt - min_pt)
			return {
				"center": clamped_aabb.get_center(),
				"half_extents": clamped_aabb.size * 0.5,
			}
	var hull_aabb: AABB = get_hull_aabb_local()
	var fallback_center := Vector3(
		hull_aabb.position.x + hull_aabb.size.x * 0.30,
		get_deck_floor_y_local() + 0.65,
		hull_aabb.get_center().z
	)
	return {
		"center": fallback_center,
		"half_extents": Vector3(hull_aabb.size.x * 0.20, 0.65, hull_aabb.size.z * 0.42),
	}


func transform_point_from_previous_frame(world_point: Vector3) -> Vector3:
	var local_prev: Vector3 = _previous_global_transform.affine_inverse() * world_point
	return global_transform * local_prev


func set_pilot_input(throttle: float, steer: float) -> void:
	_pilot_throttle = clampf(throttle, -1.0, 1.0)
	_pilot_steer = clampf(steer, -1.0, 1.0)


func clear_pilot_input() -> void:
	_pilot_throttle = 0.0
	_pilot_steer = 0.0


func toggle_autopilot() -> bool:
	if autopilot_enabled:
		autopilot_enabled = false
		autopilot_target_speed = 0.0
	else:
		autopilot_enabled = true
		autopilot_target_speed = maxf(current_forward_speed, max_forward_speed * 0.55)
	return autopilot_enabled


func stop_autopilot() -> bool:
	if not autopilot_enabled:
		return false
	autopilot_enabled = false
	autopilot_target_speed = 0.0
	clear_pilot_input()
	current_forward_speed *= 0.25
	return true


func set_headlight_enabled(enabled: bool) -> void:
	headlight_enabled = enabled


func toggle_headlight() -> bool:
	headlight_enabled = not headlight_enabled
	return headlight_enabled


func is_headlight_enabled() -> bool:
	return headlight_enabled


func set_siren_enabled(enabled: bool) -> void:
	siren_enabled = enabled


func toggle_siren() -> bool:
	siren_enabled = not siren_enabled
	return siren_enabled


func is_siren_enabled() -> bool:
	return siren_enabled


func has_light_upgrade(upgrade_id: StringName) -> bool:
	return _installed_light_upgrades.has(upgrade_id)


func apply_light_upgrade(upgrade: BoatLightUpgradeData) -> bool:
	if upgrade == null or not upgrade.is_valid():
		return false
	if has_light_upgrade(upgrade.upgrade_id):
		return false

	if upgrade.target_slot == BoatLightUpgradeData.LightSlot.FAROL:
		if farol_light != null:
			farol_light.light_energy = upgrade.light_energy
			farol_light.spot_range = upgrade.light_range
			farol_light.spot_angle = upgrade.spot_angle_degrees
			farol_light.light_color = upgrade.light_color
			farol_light.light_volumetric_fog_energy = upgrade.volumetric_fog_energy
		if farol_water_influence != null:
			farol_water_influence.penetration_depth = upgrade.light_range
			farol_water_influence.custom_range_override = upgrade.light_range
			farol_water_influence.custom_angle_degrees_override = upgrade.spot_angle_degrees
	else:
		siren_rotation_speed = upgrade.siren_rotation_speed_rad
		if sirene_light != null:
			sirene_light.rotation_speed_rad = upgrade.siren_rotation_speed_rad
			sirene_light.omni_max_energy = maxf(upgrade.light_energy, 0.9)
		if sirene_beacon_spot != null:
			sirene_beacon_spot.light_energy = maxf(upgrade.light_energy * 2.5, 4.0)
			sirene_beacon_spot.spot_range = upgrade.light_range
			sirene_beacon_spot.spot_angle = upgrade.spot_angle_degrees
			sirene_beacon_spot.light_color = upgrade.light_color
		if sirene_omni != null:
			sirene_omni.light_color = upgrade.light_color

	_installed_light_upgrades[upgrade.upgrade_id] = true
	_apply_light_states()
	return true


func get_last_frame_delta_position() -> Vector3:
	return _last_frame_delta_position


func get_last_frame_delta_yaw() -> float:
	return _last_frame_delta_yaw


func get_pilot_stand_global_position() -> Vector3:
	var cabin_floor_y: float = get_cabin_floor_y_local()
	var wheel_info: Dictionary = get_part_bounds_local("volante")
	if bool(wheel_info["valid"]):
		var wheel_aabb: AABB = wheel_info["aabb"] as AABB
		var back_offset: float = maxf(wheel_aabb.size.x * 1.6, 0.58)
		return to_global(Vector3(wheel_aabb.end.x + back_offset, cabin_floor_y + 0.01, wheel_aabb.get_center().z))

	var panel_info: Dictionary = get_part_bounds_local("painel de controle")
	if bool(panel_info["valid"]):
		var panel_aabb: AABB = panel_info["aabb"] as AABB
		return to_global(Vector3(panel_aabb.end.x + 0.65, cabin_floor_y + 0.01, panel_aabb.get_center().z))

	var cabin_aabb: AABB = get_cabin_aabb_local()
	return to_global(Vector3(cabin_aabb.get_center().x + 0.45, cabin_floor_y + 0.01, cabin_aabb.get_center().z))


func get_tether_anchor_global_position() -> Vector3:
	if tether_reel != null:
		return tether_reel.get_anchor_global_position()
	var reel_info: Dictionary = get_part_bounds_local("carretel_corda")
	if bool(reel_info["valid"]):
		return to_global(reel_info["origin"] as Vector3)
	var hull_aabb: AABB = get_hull_aabb_local()
	return to_global(Vector3(hull_aabb.end.x - 0.5, get_deck_floor_y_local() + 0.45, hull_aabb.position.z + 0.45))


func get_tether_reel() -> TetherReel:
	return tether_reel


func get_heavy_cargo_stow_local_position(slot_index: int = 0, object_half_height: float = 0.28) -> Vector3:
	var hull_aabb: AABB = get_hull_aabb_local()
	var cabin_aabb: AABB = get_cabin_aabb_local()
	var deck_y: float = get_deck_floor_y_local()
	var col_idx: int = slot_index % 2
	var layer_idx: int = int(slot_index / 2)
	var stow_x: float = clampf(
		cabin_aabb.end.x + 0.38 + float(col_idx) * 0.65,
		cabin_aabb.end.x + 0.30,
		hull_aabb.end.x - 0.85
	)
	var stow_y: float = deck_y + object_half_height + float(layer_idx) * (object_half_height * 2.0 + 0.02)
	var stow_z: float = hull_aabb.get_center().z - hull_aabb.size.z * 0.28
	return Vector3(stow_x, stow_y, stow_z)


func get_deck_spawn_global_position() -> Vector3:
	var hull_aabb: AABB = get_hull_aabb_local()
	var cabin_aabb: AABB = get_cabin_aabb_local()
	var base_corda_info: Dictionary = get_part_bounds_local("base_corda")
	var aft_start_x: float = cabin_aabb.end.x
	var aft_end_x: float = (
		(base_corda_info["aabb"] as AABB).position.x
		if bool(base_corda_info["valid"])
		else hull_aabb.end.x - 0.65
	)
	var spawn_x: float = lerpf(aft_start_x, maxf(aft_end_x, aft_start_x + 0.5), 0.5)
	return to_global(Vector3(spawn_x, get_deck_floor_y_local() + 0.04, hull_aabb.get_center().z))


func get_deck_return_local_position() -> Vector3:
	var hull_aabb: AABB = get_hull_aabb_local()
	var cabin_aabb: AABB = get_cabin_aabb_local()
	var deck_y: float = get_deck_floor_y_local()
	var ladder_info: Dictionary = get_part_bounds_local("escada")
	if bool(ladder_info["valid"]):
		var escada_aabb: AABB = ladder_info["aabb"] as AABB
		var ret_x: float = clampf(
			escada_aabb.get_center().x,
			cabin_aabb.end.x + 0.55,
			hull_aabb.end.x - 0.90
		)
		var ret_z: float = clampf(
			escada_aabb.position.z - 0.40,
			hull_aabb.position.z + 0.70,
			hull_aabb.end.z - 0.95
		)
		return Vector3(ret_x, deck_y + 0.02, ret_z)
	return to_local(get_deck_spawn_global_position())


func get_deck_return_global_position() -> Vector3:
	return to_global(get_deck_return_local_position())


func get_ladder_climb_anchors_local() -> Dictionary:
	var deck_y: float = get_deck_floor_y_local()
	var deck_exit: Vector3 = get_deck_return_local_position()
	var ladder_info: Dictionary = get_part_bounds_local("escada")
	if not bool(ladder_info["valid"]):
		return {
			"valid": false,
			"bottom_local": deck_exit + Vector3(0.0, -1.2, 1.0),
			"rail_top_local": deck_exit + Vector3(0.0, 0.58, 0.9),
			"crest_local": deck_exit + Vector3(0.0, 0.62, 0.45),
			"deck_exit_local": deck_exit,
			"inward_local_dir": Vector3(0.0, 0.0, -1.0),
		}
	var escada_aabb: AABB = ladder_info["aabb"] as AABB
	var hull_aabb: AABB = get_hull_aabb_local()
	var cx: float = escada_aabb.get_center().x
	var rung_plane_z: float = escada_aabb.end.z - 0.02
	var bottom_local := Vector3(cx, escada_aabb.position.y + 0.12, rung_plane_z + 0.28)
	var gunwale_top_y: float = maxf(deck_y + 0.56, hull_aabb.end.y - 0.09)
	var rail_top_local := Vector3(cx, gunwale_top_y + 0.04, rung_plane_z + 0.26)
	var crest_local := Vector3(cx, gunwale_top_y + 0.08, escada_aabb.position.z + 0.08)
	return {
		"valid": true,
		"bottom_local": bottom_local,
		"rail_top_local": rail_top_local,
		"crest_local": crest_local,
		"deck_exit_local": deck_exit,
		"inward_local_dir": Vector3(0.0, 0.0, -1.0),
		"ladder_aabb": escada_aabb,
	}


func get_camera_focus_global_position() -> Vector3:
	var hull_aabb: AABB = get_hull_aabb_local()
	var cabin_aabb: AABB = get_cabin_aabb_local()
	var deck_y: float = get_deck_floor_y_local()
	var focus_y: float = lerpf(deck_y, cabin_aabb.end.y, 0.45)
	return to_global(Vector3(hull_aabb.get_center().x, focus_y, hull_aabb.get_center().z))


func get_hull_aabb_local() -> AABB:
	var hull_info: Dictionary = get_part_bounds_local("casco")
	if bool(hull_info["valid"]):
		return hull_info["aabb"] as AABB
	var visual_aabb: AABB = _compute_visual_aabb_local()
	if visual_aabb.size.length_squared() > 0.0001:
		return visual_aabb
	return AABB(Vector3(-3.169, -0.554, -0.901), Vector3(6.002, 1.094, 1.846))


func get_cabin_aabb_local() -> AABB:
	var cabin_info: Dictionary = get_part_bounds_local("cabine")
	if bool(cabin_info["valid"]):
		return cabin_info["aabb"] as AABB
	var hull_aabb: AABB = get_hull_aabb_local()
	var deck_y: float = hull_aabb.position.y + hull_aabb.size.y * 0.74
	return AABB(
		Vector3(hull_aabb.position.x + hull_aabb.size.x * 0.07, deck_y, hull_aabb.position.z + 0.11),
		Vector3(hull_aabb.size.x * 0.46, 1.34, hull_aabb.size.z * 0.89)
	)


func get_deck_floor_y_local() -> float:
	var cabin_info: Dictionary = get_part_bounds_local("cabine")
	var base_corda_info: Dictionary = get_part_bounds_local("base_corda")
	if bool(cabin_info["valid"]) and bool(base_corda_info["valid"]):
		var c_y: float = (cabin_info["aabb"] as AABB).position.y
		var b_y: float = (base_corda_info["aabb"] as AABB).position.y
		return minf(c_y, b_y)
	if bool(base_corda_info["valid"]):
		return (base_corda_info["aabb"] as AABB).position.y
	if bool(cabin_info["valid"]):
		return (cabin_info["aabb"] as AABB).position.y
	var hull_aabb: AABB = get_hull_aabb_local()
	return hull_aabb.position.y + hull_aabb.size.y * 0.74


func get_cabin_floor_y_local() -> float:
	var cabin_aabb: AABB = get_cabin_aabb_local()
	var deck_y: float = get_deck_floor_y_local()
	return deck_y + maxf(cabin_aabb.size.y * 0.022, 0.03)


func get_deck_bounds_local(strict: bool = false) -> AABB:
	var hull_aabb: AABB = get_hull_aabb_local()
	var cabin_aabb: AABB = get_cabin_aabb_local()
	var deck_y: float = get_deck_floor_y_local()
	var hull_center_z: float = hull_aabb.get_center().z
	var x_min: float = hull_aabb.position.x + (0.45 if strict else 0.25)
	var x_max: float = hull_aabb.end.x - (0.30 if strict else 0.14)
	var y_min: float = deck_y - (0.22 if strict else 0.28)
	var y_max: float = maxf(
		cabin_aabb.end.y + (0.35 if strict else 0.15),
		deck_y + (2.60 if strict else 2.25)
	)
	var half_z: float = hull_aabb.size.z * (0.43 if strict else 0.47)
	var min_pt := Vector3(x_min, y_min, hull_center_z - half_z)
	var size_vec := Vector3(
		maxf(x_max - x_min, 0.5),
		maxf(y_max - y_min, 0.5),
		maxf(half_z * 2.0, 0.4)
	)
	return AABB(min_pt, size_vec)


func is_local_point_on_deck(local_pos: Vector3, strict: bool = false) -> bool:
	return get_deck_bounds_local(strict).has_point(local_pos)


func find_visual_part(part_name: String, allow_substring_fallback: bool = false) -> MeshInstance3D:
	if visual_root == null:
		return null
	if _model_parts_cache.is_empty():
		_refresh_model_part_cache()
	var key: String = part_name.strip_edges().to_lower()
	if _model_parts_cache.has(key):
		var cached: MeshInstance3D = _model_parts_cache[key] as MeshInstance3D
		if is_instance_valid(cached):
			return cached
	if allow_substring_fallback and not key.is_empty():
		for cached_name: String in _model_parts_cache.keys():
			if cached_name.contains(key):
				var candidate: MeshInstance3D = _model_parts_cache[cached_name] as MeshInstance3D
				if is_instance_valid(candidate):
					return candidate
	return null


func get_part_bounds_local(part_name: String, allow_substring_fallback: bool = false) -> Dictionary:
	var mesh_node: MeshInstance3D = find_visual_part(part_name, allow_substring_fallback)
	if mesh_node == null or mesh_node.mesh == null:
		return {
			"valid": false,
			"aabb": AABB(),
			"origin": Vector3.ZERO,
			"node": null,
		}
	var to_boat: Transform3D = _transform_to_boat_local(mesh_node)
	return {
		"valid": true,
		"aabb": to_boat * mesh_node.mesh.get_aabb(),
		"origin": to_boat.origin,
		"node": mesh_node,
	}


func set_ocean(target_ocean: Ocean) -> void:
	ocean = target_ocean
	_sync_ocean_water_mask()


func rebuild_collisions() -> int:
	if collision_body == null:
		return 0
	var count: int = collision_body.rebuild_collision()
	if cabin_collision != null:
		collision_body.fit_cabin_water_blocker(cabin_collision)
	return count


func swap_visual_scene(
	new_visual_scene: PackedScene,
	should_rebuild_collisions: bool = true,
	refit_buoyancy: bool = true
) -> Node3D:
	if visual_root == null or new_visual_scene == null:
		return null

	var swap_parent: Node3D = visual_pivot if visual_pivot != null else visual_root
	if visual_pivot != null:
		visual_pivot.transform = _visual_pivot_rest_transform

	for child: Node in swap_parent.get_children():
		swap_parent.remove_child(child)
		child.queue_free()

	var instance: Node3D = new_visual_scene.instantiate() as Node3D
	if instance == null:
		return null

	if visual_pivot != null:
		instance.position = -_visual_pivot_rest_transform.origin
	swap_parent.add_child(instance)
	_farol_lens_material = null
	_sirene_dome_material = null

	if should_rebuild_collisions:
		rebuild_collisions()
	_sync_boat_structure_from_visual(refit_buoyancy)
	if tether_reel != null and tether_reel.has_method(&"invalidate_visual_cache"):
		tether_reel.invalidate_visual_cache()
		if tether_reel.has_method(&"get_crank_controller"):
			var crank_ctrl: WinchCrankController = tether_reel.get_crank_controller()
			if crank_ctrl != null and crank_ctrl.has_method(&"rebind_visual_part"):
				crank_ctrl.rebind_visual_part()
	if motion_animator != null and motion_animator.has_method(&"rebind_visual_rig"):
		motion_animator.rebind_visual_rig()

	sync_visual_attachments_to_pivot()
	_sync_ocean_water_mask()
	return instance


func fit_buoyancy_points_to_visual(margin_ratio: float = 0.8) -> void:
	if visual_root == null:
		return
	var bounds: AABB = get_hull_aabb_local()
	if bounds.size.length_squared() <= 0.0001:
		return

	var clamped_margin: float = clampf(margin_ratio, 0.2, 1.0)
	var center: Vector3 = bounds.get_center()
	var half_x: float = bounds.size.x * 0.5 * clamped_margin
	var half_z: float = bounds.size.z * 0.5 * clamped_margin

	if bow_point != null:
		bow_point.position = Vector3(center.x - half_x, 0.0, center.z)
	if stern_point != null:
		stern_point.position = Vector3(center.x + half_x, 0.0, center.z)
	if port_point != null:
		port_point.position = Vector3(center.x, 0.0, center.z - half_z)
	if starboard_point != null:
		starboard_point.position = Vector3(center.x, 0.0, center.z + half_z)


func _sync_boat_structure_from_visual(refit_buoyancy: bool = true) -> void:
	_refresh_model_part_cache()
	if refit_buoyancy:
		fit_buoyancy_points_to_visual()

	var hull_aabb: AABB = get_hull_aabb_local()
	var cabin_aabb: AABB = get_cabin_aabb_local()
	var deck_y: float = get_deck_floor_y_local()

	if collision_body != null and cabin_collision != null:
		collision_body.fit_cabin_water_blocker(cabin_collision)
	if water_mask_volume != null:
		water_mask_volume.fit_to_hull_aabb(hull_aabb, deck_y)
	if bow_wave_area != null:
		bow_wave_area.fit_to_hull_aabb(hull_aabb, -waterline_offset)

	var cabin_info: Dictionary = get_part_bounds_local("cabine")
	if cabin_marker != null:
		cabin_marker.position = (
			cabin_info["origin"] as Vector3
			if bool(cabin_info["valid"])
			else cabin_aabb.get_center()
		)

	var panel_info: Dictionary = get_part_bounds_local("painel de controle")
	if control_panel_marker != null:
		if bool(panel_info["valid"]):
			control_panel_marker.position = (panel_info["aabb"] as AABB).get_center()
		else:
			control_panel_marker.position = Vector3(
				cabin_aabb.position.x + cabin_aabb.size.x * 0.35,
				deck_y + 0.45,
				cabin_aabb.get_center().z
			)

	var ladder_info: Dictionary = get_part_bounds_local("escada")
	if ladder_marker != null and bool(ladder_info["valid"]):
		ladder_marker.position = (ladder_info["aabb"] as AABB).get_center()

	var reel_info: Dictionary = get_part_bounds_local("carretel_corda")
	if tether_reel != null and bool(reel_info["valid"]):
		tether_reel.position = reel_info["origin"] as Vector3
		_tether_reel_rest_transform = tether_reel.transform
	elif tether_reel != null:
		_tether_reel_rest_transform = tether_reel.transform

	_sync_lights_from_visual(cabin_aabb)
	_sync_panel_buttons_from_visual()
	_ensure_panel_instruments(true)
	sync_visual_attachments_to_pivot()


func sync_visual_attachments_to_pivot() -> void:
	if visual_pivot == null:
		return
	var delta_xform: Transform3D = visual_pivot.transform * _visual_pivot_rest_transform.affine_inverse()
	if lights_root != null:
		lights_root.transform = delta_xform
	if tether_reel != null:
		tether_reel.transform = delta_xform * _tether_reel_rest_transform
	if _panel_buttons_root != null and is_instance_valid(_panel_buttons_root):
		_panel_buttons_root.transform = delta_xform


func _ensure_panel_instruments(force_rebind: bool = false) -> void:
	var created: bool = false
	if _panel_instruments == null or not is_instance_valid(_panel_instruments):
		_panel_instruments = get_node_or_null(NodePath("PanelInstruments")) as BoatPanelInstruments
	if _panel_instruments == null:
		_panel_instruments = PANEL_INSTRUMENTS_SCRIPT.new() as BoatPanelInstruments
		_panel_instruments.name = "PanelInstruments"
		add_child(_panel_instruments)
		_sync_panel_instruments_power()
		created = true
	if created or force_rebind:
		_panel_instruments.bind_boat(self)

	var radar_created: bool = false
	if _radar_controller == null or not is_instance_valid(_radar_controller):
		_radar_controller = get_node_or_null(NodePath("RadarController")) as BoatRadarController
	if _radar_controller == null:
		_radar_controller = RADAR_CONTROLLER_SCRIPT.new() as BoatRadarController
		_radar_controller.name = "RadarController"
		add_child(_radar_controller)
		_sync_panel_instruments_power()
		radar_created = true
	if radar_created or force_rebind:
		_radar_controller.bind_boat(self)


func _sync_panel_instruments_power() -> void:
	var power_on: bool = _is_player_piloting or autopilot_enabled
	if _panel_instruments != null and is_instance_valid(_panel_instruments):
		_panel_instruments.set_active(power_on)
	if _radar_controller != null and is_instance_valid(_radar_controller):
		_radar_controller.set_active(power_on)


func set_piloting_instruments_active(active: bool) -> void:
	_is_player_piloting = active
	_ensure_panel_instruments(false)
	_sync_panel_instruments_power()


func get_panel_instruments() -> BoatPanelInstruments:
	_ensure_panel_instruments(false)
	return _panel_instruments


func get_radar_controller() -> BoatRadarController:
	_ensure_panel_instruments(false)
	return _radar_controller


func _sync_lights_from_visual(cabin_aabb: AABB) -> void:
	if lights_root != null:
		lights_root.transform = Transform3D.IDENTITY

	if deck_lantern != null and deck_lantern.position.is_zero_approx():
		deck_lantern.position = Vector3(
			cabin_aabb.end.x - 0.35,
			cabin_aabb.end.y - 0.25,
			cabin_aabb.get_center().z
		)

	if farol_water_influence != null:
		farol_water_influence.transform = Transform3D.IDENTITY

	var farol_info: Dictionary = get_part_bounds_local("farol")
	if farol_light != null and bool(farol_info["valid"]):
		var farol_aabb: AABB = farol_info["aabb"] as AABB
		farol_light.position = Vector3(
			farol_aabb.position.x - 0.05,
			farol_aabb.get_center().y,
			farol_aabb.get_center().z
		)
		farol_light.transform.basis = Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, deg_to_rad(farol_pitch_degrees))
		var farol_mesh: MeshInstance3D = farol_info["node"] as MeshInstance3D
		if farol_mesh != null and farol_mesh.mesh != null and farol_mesh.mesh.get_surface_count() > 1:
			_farol_lens_material = _ensure_unique_surface_material(farol_mesh, 1)

	var sirene_info: Dictionary = get_part_bounds_local("sirene")
	if sirene_light != null and bool(sirene_info["valid"]):
		var sirene_aabb: AABB = sirene_info["aabb"] as AABB
		sirene_light.position = Vector3(
			sirene_aabb.get_center().x,
			lerpf(sirene_aabb.position.y, sirene_aabb.end.y, 0.78),
			sirene_aabb.get_center().z
		)
		sirene_light.rotation_speed_rad = siren_rotation_speed
		sirene_light.pulse_speed = siren_pulse_speed
		sirene_light.omni_min_energy = siren_omni_min_energy
		sirene_light.omni_max_energy = siren_omni_max_energy
		var sirene_mesh: MeshInstance3D = sirene_info["node"] as MeshInstance3D
		if sirene_mesh != null and sirene_mesh.mesh != null and sirene_mesh.mesh.get_surface_count() > 0:
			_sirene_dome_material = _ensure_unique_surface_material(sirene_mesh, 0)
		sirene_light.set_dome_material(_sirene_dome_material)

	_apply_light_states()


func _sync_panel_buttons_from_visual() -> void:
	if _panel_buttons_root == null or not is_instance_valid(_panel_buttons_root):
		_panel_buttons_root = get_node_or_null(NodePath("PanelButtonHitboxes")) as Node3D
	if _panel_buttons_root == null:
		_panel_buttons_root = Node3D.new()
		_panel_buttons_root.name = "PanelButtonHitboxes"
		add_child(_panel_buttons_root)
	_panel_buttons_root.transform = Transform3D.IDENTITY

	_farol_button_area = _ensure_panel_button_hitbox(
		_farol_button_area,
		"FarolButtonArea",
		&"botao_farol",
		PackedStringArray(["botao_farol"])
	)
	_sirene_button_area = _ensure_panel_button_hitbox(
		_sirene_button_area,
		"SireneButtonArea",
		&"botao_sirene",
		PackedStringArray(["botao_sirene", "cube_005", "cube.005"])
	)


func _ensure_panel_button_hitbox(
	existing_area: Area3D,
	area_name: String,
	button_id: StringName,
	part_candidates: PackedStringArray
) -> Area3D:
	var btn_info: Dictionary = {}
	for candidate: String in part_candidates:
		var info: Dictionary = get_part_bounds_local(candidate)
		if bool(info["valid"]):
			btn_info = info
			break

	var area: Area3D = existing_area
	if area == null or not is_instance_valid(area):
		area = _panel_buttons_root.get_node_or_null(NodePath(area_name)) as Area3D
	if area == null:
		area = Area3D.new()
		area.name = area_name
		_panel_buttons_root.add_child(area)

	area.set_meta(&"panel_button_id", button_id)
	area.collision_layer = PANEL_BUTTON_COLLISION_LAYER
	area.collision_mask = 0
	area.monitoring = false
	area.monitorable = true
	area.input_ray_pickable = true

	if btn_info.is_empty():
		area.visible = false
		return area

	area.visible = true
	var btn_aabb: AABB = btn_info["aabb"] as AABB
	area.transform = Transform3D(Basis.IDENTITY, btn_aabb.get_center())

	var col_shape: CollisionShape3D = area.get_node_or_null(NodePath("CollisionShape3D")) as CollisionShape3D
	if col_shape == null:
		col_shape = CollisionShape3D.new()
		col_shape.name = "CollisionShape3D"
		area.add_child(col_shape)

	var box: BoxShape3D = col_shape.shape as BoxShape3D
	if box == null:
		box = BoxShape3D.new()
		col_shape.shape = box
	box.size = Vector3(
		maxf(btn_aabb.size.x + 0.035, 0.075),
		maxf(btn_aabb.size.y + 0.030, 0.095),
		maxf(btn_aabb.size.z + 0.014, 0.065)
	)
	col_shape.transform = Transform3D.IDENTITY
	return area


func get_aimed_panel_button(camera: Camera3D, max_distance: float = 2.5) -> StringName:
	if camera == null or not is_inside_tree() or not camera.is_inside_tree():
		return &""
	var vp: Viewport = camera.get_viewport()
	if vp == null:
		return &""
	var world_3d: World3D = get_world_3d()
	if world_3d == null:
		return &""
	var space_state: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	if space_state == null:
		return &""

	var screen_center: Vector2 = vp.get_visible_rect().size * 0.5
	var ray_origin: Vector3 = camera.project_ray_origin(screen_center)
	var ray_dir: Vector3 = camera.project_ray_normal(screen_center)
	var query := PhysicsRayQueryParameters3D.create(
		ray_origin,
		ray_origin + ray_dir * max_distance,
		PANEL_BUTTON_COLLISION_LAYER
	)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.hit_from_inside = true

	var hit: Dictionary = space_state.intersect_ray(query)
	if hit.is_empty():
		return &""
	var collider: Variant = hit.get("collider", null)
	if collider is Area3D:
		var area: Area3D = collider as Area3D
		if area.has_meta(&"panel_button_id"):
			return StringName(str(area.get_meta(&"panel_button_id")))
	return &""


func activate_panel_button(button_id: StringName) -> bool:
	match button_id:
		&"botao_farol":
			toggle_headlight()
			return true
		&"botao_sirene":
			toggle_siren()
			return true
		_:
			return false


func _ensure_unique_surface_material(mesh_instance: MeshInstance3D, surface_idx: int) -> BaseMaterial3D:
	if mesh_instance == null or mesh_instance.mesh == null:
		return null
	if surface_idx < 0 or surface_idx >= mesh_instance.mesh.get_surface_count():
		return null
	var mat: Material = mesh_instance.get_surface_override_material(surface_idx)
	if mat == null:
		mat = mesh_instance.mesh.surface_get_material(surface_idx)
	if mat is BaseMaterial3D:
		var dup_mat: BaseMaterial3D = (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
		mesh_instance.set_surface_override_material(surface_idx, dup_mat)
		return dup_mat
	return null


func _resolve_farol_light() -> SpotLight3D:
	var nested: SpotLight3D = get_node_or_null(NodePath("MountPoints/Lights/WaterLightInfluence/FarolLight")) as SpotLight3D
	if nested != null:
		return nested
	return get_node_or_null(NodePath("MountPoints/Lights/FarolLight")) as SpotLight3D


func _apply_light_states() -> void:
	if farol_water_influence != null:
		farol_water_influence.enabled = headlight_enabled
	if farol_light != null:
		farol_light.visible = headlight_enabled
	if _farol_lens_material != null:
		_farol_lens_material.emission_enabled = headlight_enabled
		_farol_lens_material.emission = Color(1.0, 0.94, 0.80, 1.0)
		_farol_lens_material.emission_energy_multiplier = 2.6 if headlight_enabled else 0.0

	if sirene_light != null:
		sirene_light.set_dome_material(_sirene_dome_material)
		sirene_light.set_enabled(siren_enabled)
	else:
		if sirene_omni != null:
			sirene_omni.visible = siren_enabled
			if not siren_enabled:
				sirene_omni.light_energy = 0.0
		if sirene_beacon_spot != null:
			sirene_beacon_spot.visible = siren_enabled
		if _sirene_dome_material != null:
			_sirene_dome_material.emission_enabled = siren_enabled
			_sirene_dome_material.emission = Color(1.0, 0.28, 0.06, 1.0)
			if not siren_enabled:
				_sirene_dome_material.emission_energy_multiplier = 0.0


func _refresh_model_part_cache() -> void:
	_model_parts_cache.clear()
	if visual_root == null:
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_visual_meshes(visual_root, meshes)
	for mesh_instance: MeshInstance3D in meshes:
		var key: String = mesh_instance.name.strip_edges().to_lower()
		if not key.is_empty() and not _model_parts_cache.has(key):
			_model_parts_cache[key] = mesh_instance
		if mesh_instance.mesh != null and not mesh_instance.mesh.resource_name.is_empty():
			var mesh_key: String = mesh_instance.mesh.resource_name.strip_edges().to_lower()
			if not mesh_key.is_empty() and not _model_parts_cache.has(mesh_key):
				_model_parts_cache[mesh_key] = mesh_instance


func _compute_visual_aabb_local() -> AABB:
	var combined := AABB()
	var has_bounds: bool = false
	var meshes: Array[MeshInstance3D] = []
	_collect_visual_meshes(visual_root, meshes)

	for mesh_instance: MeshInstance3D in meshes:
		if mesh_instance.mesh == null:
			continue
		var local_aabb: AABB = mesh_instance.mesh.get_aabb()
		var to_boat: Transform3D = _transform_to_boat_local(mesh_instance)
		var transformed_aabb: AABB = to_boat * local_aabb
		if not has_bounds:
			combined = transformed_aabb
			has_bounds = true
		else:
			combined = combined.merge(transformed_aabb)

	return combined


func _collect_visual_meshes(root: Node, out_meshes: Array[MeshInstance3D]) -> void:
	if root == null:
		return
	if root is MeshInstance3D:
		out_meshes.append(root as MeshInstance3D)
	for child: Node in root.get_children():
		_collect_visual_meshes(child, out_meshes)


func _transform_to_boat_local(node: Node3D) -> Transform3D:
	if visual_pivot != null:
		return _transform_to_boat(node)
	if is_inside_tree() and node.is_inside_tree():
		return global_transform.affine_inverse() * node.global_transform
	return _transform_to_boat(node)


func _transform_to_boat(node: Node3D) -> Transform3D:
	var result: Transform3D = Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != self:
		if current == visual_pivot:
			result = _visual_pivot_rest_transform * result
		elif current is Node3D:
			result = (current as Node3D).transform * result
		current = current.get_parent()
	return result
