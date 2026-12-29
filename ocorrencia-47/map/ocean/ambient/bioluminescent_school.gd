class_name BioluminescentSchool
extends Node3D
## Cardume bioluminescente via MultiMeshInstance3D (sem WaterLightInfluence).
## Emite school_fled_suddenly para corte seco imediato do som; nunca mostra o predador.

signal school_fled_suddenly(world_pos: Vector3, role: SchoolRole)
signal school_restored(world_pos: Vector3)

enum SchoolRole {
	REAL_WARNING = 0,
	FALSE_ALARM = 1,
	BAIT_AWAY_FROM_CABLE = 2,
}

@export_range(8, 96, 4) var organism_count: int = 36
@export var active_distance_radius: float = 85.0
@export var school_role: SchoolRole = SchoolRole.REAL_WARNING
@export var base_emission_energy: float = 1.45
@export var orbit_radius: float = 5.0
@export var bait_drift_speed: float = 1.35
@export var bait_max_drift_distance: float = 28.0
@export var flee_speed: float = 8.5
@export var flee_fade_duration: float = 1.35
@export var recover_cooldown: float = 10.0
@export var seed_offset: int = 4789

var _ocean: Ocean = null
var _focus_node: Node3D = null
var _boat_node: Node3D = null
var _multimesh_instance: MultiMeshInstance3D = null
var _multimesh: MultiMesh = null
var _material: StandardMaterial3D = null

var _home_anchor: Vector3 = Vector3(18.0, -7.5, -18.0)
var _current_center: Vector3 = Vector3(18.0, -7.5, -18.0)
var _backup_anchors: Array[Vector3] = []

var _org_phase: PackedFloat32Array = PackedFloat32Array()
var _org_radius_factor: PackedFloat32Array = PackedFloat32Array()
var _org_height_offset: PackedFloat32Array = PackedFloat32Array()
var _org_size: PackedFloat32Array = PackedFloat32Array()
var _org_world_pos: PackedVector3Array = PackedVector3Array()
var _org_flee_dir: PackedVector3Array = PackedVector3Array()

var _time: float = 0.0
var _suppressed: bool = false
var _is_fleeing: bool = false
var _flee_elapsed: float = 0.0
var _recover_timer: float = 0.0
var _glow_blend: float = 1.0
var _is_active_rendered: bool = false


func _ready() -> void:
	_setup_multimesh()
	_reset_positions_around_center()
	_update_transforms(0.0)


func bind_systems(target_ocean: Ocean, target_focus: Node3D = null, target_boat: Node3D = null) -> void:
	_ocean = target_ocean
	if target_focus != null:
		_focus_node = target_focus
	if target_boat != null:
		_boat_node = target_boat


func reposition_near_wrecks(wreck_positions: Array[Vector3]) -> void:
	_backup_anchors.clear()
	for pos: Vector3 in wreck_positions:
		var anchor_y: float = pos.y + 2.2
		if _ocean != null and is_instance_valid(_ocean):
			var sb_y: float = _ocean.get_seabed_height(pos)
			var w_y: float = _ocean.get_wave_height(pos)
			if w_y - sb_y < 4.0:
				continue
			anchor_y = clampf(sb_y + 2.8, sb_y + 1.4, w_y - 2.0)
		_backup_anchors.append(Vector3(pos.x, anchor_y, pos.z))

	if not _backup_anchors.is_empty():
		_home_anchor = _backup_anchors[0]
		_current_center = _home_anchor
		_reset_positions_around_center()
		_update_transforms(0.0)


func set_role(new_role: SchoolRole) -> void:
	school_role = new_role


func get_role() -> SchoolRole:
	return school_role


func get_role_name() -> String:
	match school_role:
		SchoolRole.FALSE_ALARM:
			return "FALSE_ALARM"
		SchoolRole.BAIT_AWAY_FROM_CABLE:
			return "BAIT_AWAY_FROM_CABLE"
		_:
			return "REAL_WARNING"


func set_suppressed(suppressed: bool) -> void:
	_suppressed = suppressed
	if suppressed and _multimesh_instance != null:
		_glow_blend = 0.0
		_is_active_rendered = false
		_multimesh_instance.visible = false
		_apply_emission_energy()
	elif not suppressed and not _is_fleeing and _recover_timer <= 0.0:
		_glow_blend = 1.0
		_apply_emission_energy()


func trigger_flee(stimulus_pos: Vector3) -> void:
	if _is_fleeing:
		return
	_is_fleeing = true
	_flee_elapsed = 0.0
	_recover_timer = maxf(recover_cooldown, flee_fade_duration + 0.5)
	for i: int in range(organism_count):
		var away: Vector3 = _org_world_pos[i] - stimulus_pos
		if away.length_squared() <= 0.0001:
			var ang: float = _org_phase[i]
			away = Vector3(cos(ang), -0.1, sin(ang))
		_org_flee_dir[i] = away.normalized()

	# Emite imediatamente para que TensionAudioController execute stop() seco sem fade.
	school_fled_suddenly.emit(get_school_world_position(), school_role)


func reset_school() -> void:
	_suppressed = false
	_is_fleeing = false
	_flee_elapsed = 0.0
	_recover_timer = 0.0
	_glow_blend = 1.0
	_current_center = _home_anchor
	_reset_positions_around_center()
	_apply_emission_energy()
	_update_transforms(0.0)


func get_school_world_position() -> Vector3:
	return _current_center


func is_glowing_active() -> bool:
	return _is_active_rendered and not _suppressed and not _is_fleeing and _recover_timer <= 0.0 and _glow_blend > 0.1


func is_fleeing() -> bool:
	return _is_fleeing


func is_suppressed() -> bool:
	return _suppressed


func _process(delta: float) -> void:
	if _multimesh_instance == null or _multimesh == null:
		return

	if _suppressed:
		_is_active_rendered = false
		_multimesh_instance.visible = false
		return

	if _is_fleeing:
		_flee_elapsed += delta
		var fade_t: float = clampf(1.0 - (_flee_elapsed / maxf(flee_fade_duration, 0.15)), 0.0, 1.0)
		_glow_blend = fade_t
		_apply_emission_energy()
		_update_transforms(delta)
		if _flee_elapsed >= flee_fade_duration:
			_is_fleeing = false
			_is_active_rendered = false
			_multimesh_instance.visible = false
		return

	if _recover_timer > 0.0:
		_recover_timer = maxf(_recover_timer - delta, 0.0)
		_is_active_rendered = false
		_multimesh_instance.visible = false
		if _recover_timer <= 0.0:
			_glow_blend = 1.0
			_current_center = _home_anchor
			_reset_positions_around_center()
			_apply_emission_energy()
			school_restored.emit(get_school_world_position())
		return

	var focus_pos: Vector3 = _get_focus_position()
	var dist_xz: float = Vector2(_current_center.x - focus_pos.x, _current_center.z - focus_pos.z).length()
	if dist_xz > active_distance_radius:
		_is_active_rendered = false
		_multimesh_instance.visible = false
		return

	_time += delta
	_update_bait_drift(delta, focus_pos)
	_is_active_rendered = true
	_multimesh_instance.visible = true
	_glow_blend = move_toward(_glow_blend, 1.0, delta * 1.4)
	_apply_emission_energy()
	_update_transforms(delta)


func _update_bait_drift(delta: float, focus_pos: Vector3) -> void:
	if school_role != SchoolRole.BAIT_AWAY_FROM_CABLE:
		_current_center = _current_center.lerp(_home_anchor, clampf(delta * 0.4, 0.0, 1.0))
		return
	if _boat_node == null or not is_instance_valid(_boat_node) or not _boat_node.is_inside_tree():
		return
	var player_dist_xz: float = Vector2(_current_center.x - focus_pos.x, _current_center.z - focus_pos.z).length()
	if player_dist_xz > 36.0:
		return

	var boat_pos: Vector3 = _boat_node.global_position
	var away_xz := Vector2(_current_center.x - boat_pos.x, _current_center.z - boat_pos.z)
	if away_xz.length_squared() <= 0.001:
		away_xz = Vector2(1.0, 0.0)
	else:
		away_xz = away_xz.normalized()

	var proposed := Vector3(
		_current_center.x + away_xz.x * bait_drift_speed * delta,
		_current_center.y,
		_current_center.z + away_xz.y * bait_drift_speed * delta
	)
	var offset_from_home := Vector2(proposed.x - _home_anchor.x, proposed.z - _home_anchor.z)
	if offset_from_home.length() > bait_max_drift_distance:
		offset_from_home = offset_from_home.normalized() * bait_max_drift_distance
		proposed.x = _home_anchor.x + offset_from_home.x
		proposed.z = _home_anchor.z + offset_from_home.y

	var max_op_r: float = 240.0
	if _ocean != null and is_instance_valid(_ocean):
		max_op_r = maxf(_ocean.get_operational_radius() - 32.0, 60.0)
		var sb_y: float = _ocean.get_seabed_height(proposed)
		var w_y: float = _ocean.get_wave_height(proposed)
		proposed.y = clampf(proposed.y, sb_y + 1.4, w_y - 1.8)
	var rad_xz := Vector2(proposed.x, proposed.z)
	if rad_xz.length() > max_op_r:
		rad_xz = rad_xz.normalized() * max_op_r
		proposed.x = rad_xz.x
		proposed.z = rad_xz.y

	_current_center = proposed


func _setup_multimesh() -> void:
	if _multimesh_instance != null and is_instance_valid(_multimesh_instance):
		return

	var geo := SphereMesh.new()
	geo.radius = 0.085
	geo.height = 0.17
	geo.radial_segments = 6
	geo.rings = 3

	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.mesh = geo
	_multimesh.instance_count = organism_count

	_org_phase.resize(organism_count)
	_org_radius_factor.resize(organism_count)
	_org_height_offset.resize(organism_count)
	_org_size.resize(organism_count)
	_org_world_pos.resize(organism_count)
	_org_flee_dir.resize(organism_count)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_offset
	for i: int in range(organism_count):
		_org_phase[i] = rng.randf_range(0.0, TAU)
		_org_radius_factor[i] = rng.randf_range(0.22, 1.0)
		_org_height_offset[i] = rng.randf_range(-1.6, 1.6)
		_org_size[i] = rng.randf_range(0.65, 1.25)
		_org_flee_dir[i] = Vector3.RIGHT

	# Material emissivo calibrado para AgX (SEM adicionar nós em WaterLightInfluence).
	_material = StandardMaterial3D.new()
	_material.albedo_color = Color(0.16, 0.42, 0.46, 1.0)
	_material.emission_enabled = true
	_material.emission = Color(0.24, 0.72, 0.78, 1.0)
	_material.emission_energy_multiplier = base_emission_energy
	_material.roughness = 0.42

	_multimesh_instance = MultiMeshInstance3D.new()
	_multimesh_instance.name = "BioluminescentMultiMesh"
	_multimesh_instance.top_level = true
	_multimesh_instance.transform = Transform3D.IDENTITY
	_multimesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_multimesh_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_multimesh_instance.custom_aabb = AABB(Vector3(-400.0, -140.0, -400.0), Vector3(800.0, 180.0, 800.0))
	_multimesh_instance.multimesh = _multimesh
	_multimesh_instance.material_override = _material
	add_child(_multimesh_instance)
	_multimesh_instance.global_transform = Transform3D.IDENTITY


func _reset_positions_around_center() -> void:
	for i: int in range(organism_count):
		var ang: float = _org_phase[i]
		var rad: float = orbit_radius * _org_radius_factor[i]
		_org_world_pos[i] = _current_center + Vector3(cos(ang) * rad, _org_height_offset[i], sin(ang) * rad)


func _update_transforms(delta: float) -> void:
	if _multimesh == null:
		return
	var s_mult: float = clampf(_glow_blend, 0.0, 1.0)
	for i: int in range(organism_count):
		var pos: Vector3 = _org_world_pos[i]
		if _is_fleeing:
			pos += _org_flee_dir[i] * (flee_speed * delta)
		else:
			var ang: float = _org_phase[i] + _time * (0.48 + (1.0 - _org_radius_factor[i]) * 0.35)
			var rad: float = orbit_radius * _org_radius_factor[i]
			var bob: float = sin(_time * 1.8 + _org_phase[i] * 3.0) * 0.42
			var desired := Vector3(
				_current_center.x + cos(ang) * rad,
				_current_center.y + _org_height_offset[i] + bob,
				_current_center.z + sin(ang) * rad
			)
			pos = pos.lerp(desired, clampf(delta * 3.0, 0.0, 1.0))

		if _ocean != null and is_instance_valid(_ocean):
			var sb_y: float = _ocean.get_seabed_height(pos)
			var w_y: float = _ocean.get_wave_height(pos)
			if w_y - sb_y > 2.4:
				pos.y = clampf(pos.y, sb_y + 0.9, w_y - 1.3)

		_org_world_pos[i] = pos
		var pulse: float = 0.85 + 0.15 * sin(_time * 3.1 + _org_phase[i] * 4.0)
		var s_val: float = _org_size[i] * s_mult * pulse
		var xform := Transform3D(Basis.IDENTITY.scaled(Vector3(s_val, s_val, s_val)), pos)
		_multimesh.set_instance_transform(i, xform)


func _apply_emission_energy() -> void:
	if _material != null:
		_material.emission_energy_multiplier = maxf(base_emission_energy * clampf(_glow_blend, 0.0, 1.0), 0.0)


func _get_focus_position() -> Vector3:
	if _focus_node != null and is_instance_valid(_focus_node) and _focus_node.is_inside_tree():
		return _focus_node.global_position
	if is_inside_tree():
		var vp: Viewport = get_viewport()
		var cam: Camera3D = vp.get_camera_3d() if vp != null else null
		if cam != null:
			return cam.global_position
	return Vector3.ZERO
