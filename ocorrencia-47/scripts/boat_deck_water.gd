extends Node3D
class_name BoatDeckWater

signal water_level_changed(level: float)

const DECK_WATER_SHADER := preload("res://shaders/deck_water.gdshader")
const COCKPIT_CENTER_LOCAL := Vector3(-0.025, 0.16, 1.25)

const GUNWALE_PROBES: Array[Dictionary] = [
	{"pos": Vector3(-0.72, 0.44, -2.15), "weight": 1.15, "bow_factor": 1.0},
	{"pos": Vector3(0.67, 0.44, -2.15), "weight": 1.15, "bow_factor": 1.0},
	{"pos": Vector3(-0.88, 0.32, 0.42), "weight": 1.0, "bow_factor": 0.65},
	{"pos": Vector3(0.83, 0.32, 0.42), "weight": 1.0, "bow_factor": 0.65},
	{"pos": Vector3(-0.87, 0.29, 2.25), "weight": 0.95, "bow_factor": 0.35},
	{"pos": Vector3(0.82, 0.29, 2.25), "weight": 0.95, "bow_factor": 0.35},
]

@export var boat: RigidBody3D
@export var ocean: Node3D
@export var water_atmosphere: Node

@export_group("Wave Intake & Drainage")
@export var freeboard_runup_window: float = 0.38
@export var wave_intake_scale: float = 0.46
@export var base_drain_rate: float = 0.055
@export var pressure_drain_rate: float = 0.048
@export var max_water_weight_force: float = 1350.0
@export var max_extra_drag_ratio: float = 0.12
@export var splash_audio_cooldown: float = 0.62

var water_level: float = 0.0

var _deck_water_mesh: MeshInstance3D
var _deck_water_mat: ShaderMaterial
var _splash_particles: GPUParticles3D
var _splash_process_mat: ParticleProcessMaterial
var _splash_audio: AudioStreamPlayer3D
var _slosh_audio: AudioStreamPlayer3D

var _wave_time: float = 0.0
var _agitation: float = 0.0
var _slosh_offset: Vector2 = Vector2.ZERO
var _slosh_velocity: Vector2 = Vector2.ZERO
var _splash_cooldown: float = 0.0
var _debug_splash_timer: float = 0.0
var _debug_splash_origin: Vector3 = Vector3(0.67, 0.44, -1.65)
var _pending_linear_impulse: Vector3 = Vector3.ZERO
var _pending_torque_impulse: Vector3 = Vector3.ZERO
var _last_emitted_level: float = -1.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	# Run after Ocean (-10) and before Boat (0) so wave queries and impacts stay synchronized.
	process_physics_priority = -2
	_rng.randomize()

	if boat == null:
		boat = get_parent() as RigidBody3D
	if ocean == null:
		ocean = get_node_or_null("../../Ocean") as Node3D
	if water_atmosphere == null:
		water_atmosphere = get_node_or_null("../../WaterAtmosphere")

	_setup_deck_water_mesh()
	_setup_splash_particles()
	_setup_audio()
	_update_deck_water_visuals()


func _setup_deck_water_mesh() -> void:
	_deck_water_mesh = get_node_or_null("DeckWaterMesh") as MeshInstance3D
	if _deck_water_mesh == null:
		_deck_water_mesh = MeshInstance3D.new()
		_deck_water_mesh.name = "DeckWaterMesh"
		add_child(_deck_water_mesh)

	var plane := PlaneMesh.new()
	plane.size = Vector2(1.56, 2.76)
	plane.subdivide_width = 10
	plane.subdivide_depth = 16

	_deck_water_mat = ShaderMaterial.new()
	_deck_water_mat.shader = DECK_WATER_SHADER
	_deck_water_mat.set_shader_parameter("fill_ratio", 0.0)
	_deck_water_mat.set_shader_parameter("wave_time", 0.0)
	_deck_water_mat.set_shader_parameter("agitation", 0.0)
	_deck_water_mat.set_shader_parameter("slosh_tilt", Vector2.ZERO)

	_deck_water_mesh.mesh = plane
	_deck_water_mesh.material_override = _deck_water_mat
	_deck_water_mesh.position = Vector3(-0.025, 0.0, 1.26)
	_deck_water_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_deck_water_mesh.visible = false


func _setup_splash_particles() -> void:
	_splash_particles = get_node_or_null("SplashParticles") as GPUParticles3D
	if _splash_particles == null:
		_splash_particles = GPUParticles3D.new()
		_splash_particles.name = "SplashParticles"
		add_child(_splash_particles)

	_splash_process_mat = ParticleProcessMaterial.new()
	_splash_process_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_splash_process_mat.emission_box_extents = Vector3(0.32, 0.10, 0.45)
	_splash_process_mat.direction = Vector3(0.0, 0.72, 0.65)
	_splash_process_mat.spread = 36.0
	_splash_process_mat.initial_velocity_min = 1.6
	_splash_process_mat.initial_velocity_max = 3.8
	_splash_process_mat.gravity = Vector3(0.0, -9.8, 0.0)
	_splash_process_mat.scale_min = 0.55
	_splash_process_mat.scale_max = 1.35

	var droplet_mat := StandardMaterial3D.new()
	droplet_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	droplet_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	droplet_mat.albedo_color = Color(0.84, 0.94, 0.98, 0.72)
	droplet_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	droplet_mat.billboard_keep_scale = true

	var droplet_mesh := QuadMesh.new()
	droplet_mesh.size = Vector2(0.16, 0.16)
	droplet_mesh.material = droplet_mat

	_splash_particles.amount = 96
	_splash_particles.lifetime = 0.72
	_splash_particles.local_coords = false
	_splash_particles.emitting = false
	_splash_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_splash_particles.visibility_aabb = AABB(Vector3(-6.0, -4.0, -6.0), Vector3(12.0, 8.0, 12.0))
	_splash_particles.process_material = _splash_process_mat
	_splash_particles.draw_pass_1 = droplet_mesh


func _setup_audio() -> void:
	_splash_audio = get_node_or_null("SplashAudio") as AudioStreamPlayer3D
	if _splash_audio == null:
		_splash_audio = AudioStreamPlayer3D.new()
		_splash_audio.name = "SplashAudio"
		add_child(_splash_audio)
	_splash_audio.stream = ProceduralSFX.create_wave_deck_splash()
	_splash_audio.max_distance = 55.0
	_splash_audio.unit_size = 8.0

	_slosh_audio = get_node_or_null("SloshAudio") as AudioStreamPlayer3D
	if _slosh_audio == null:
		_slosh_audio = AudioStreamPlayer3D.new()
		_slosh_audio.name = "SloshAudio"
		add_child(_slosh_audio)
	_slosh_audio.stream = ProceduralSFX.create_deck_water_slosh_loop()
	_slosh_audio.max_distance = 40.0
	_slosh_audio.unit_size = 6.0
	_slosh_audio.position = Vector3(-0.025, 0.2, 1.3)


func _physics_process(delta: float) -> void:
	if boat == null or ocean == null:
		return

	var has_wave_state: bool = ocean.has_method("get_wave_state")
	if not has_wave_state and not ocean.has_method("get_wave_height"):
		return

	_wave_time += delta
	_splash_cooldown = maxf(0.0, _splash_cooldown - delta)
	_debug_splash_timer = maxf(0.0, _debug_splash_timer - delta)

	var com_world: Vector3 = boat.to_global(boat.center_of_mass) if boat.center_of_mass_mode == RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM else boat.global_position
	var fwd_speed: float = float(boat.get_forward_speed()) if boat.has_method("get_forward_speed") else 0.0
	var fwd_ratio: float = clampf(fwd_speed / 19.0, 0.0, 1.0)

	var intake_sum: float = 0.0
	var best_overtop: float = 0.0
	var best_probe_local: Vector3 = COCKPIT_CENTER_LOCAL
	var entry_side_x: float = 0.0
	var breach_weight_sum: float = 0.0

	for probe in GUNWALE_PROBES:
		var local_pos: Vector3 = probe["pos"]
		var probe_weight: float = float(probe["weight"])
		var bow_factor: float = float(probe["bow_factor"])
		var probe_world: Vector3 = boat.to_global(local_pos)

		var wave_y: float
		var wave_vy: float = 0.0
		if has_wave_state:
			var wave_state: Vector2 = ocean.get_wave_state(probe_world.x, probe_world.z)
			wave_y = wave_state.x
			wave_vy = wave_state.y
		else:
			wave_y = float(ocean.get_wave_height(probe_world.x, probe_world.z))

		var point_vel: Vector3 = boat.linear_velocity + boat.angular_velocity.cross(probe_world - com_world)
		var raw_overtop: float = wave_y - probe_world.y
		var rel_up: float = maxf(0.0, wave_vy - point_vel.y)
		var runup: float = clampf(rel_up * 0.14 + fwd_ratio * 0.28 * bow_factor, 0.0, 0.42) if wave_y > probe_world.y - freeboard_runup_window else 0.0
		var effective_overtop: float = raw_overtop + runup

		if effective_overtop > 0.0:
			var weighted_breach: float = effective_overtop * probe_weight
			intake_sum += weighted_breach
			entry_side_x += local_pos.x * weighted_breach
			breach_weight_sum += weighted_breach
			if effective_overtop > best_overtop:
				best_overtop = effective_overtop
				best_probe_local = local_pos

	var added: float = minf(intake_sum * wave_intake_scale, 0.85) * delta
	var drained: float = (base_drain_rate + water_level * pressure_drain_rate) * delta
	water_level = clampf(water_level + added - drained, 0.0, 1.0)

	if absf(water_level - _last_emitted_level) >= 0.01 or (water_level <= 0.001 and _last_emitted_level > 0.0):
		_last_emitted_level = water_level
		water_level_changed.emit(water_level)

	# Slosh spring driven by boat pitch/roll plus incoming breach side impulse
	var target_slosh := Vector2(-boat.global_basis.x.y, -boat.global_basis.z.y) * 0.065
	if breach_weight_sum > 0.001:
		var avg_side_x: float = clampf(entry_side_x / breach_weight_sum, -1.0, 1.0)
		_slosh_velocity.x -= avg_side_x * minf(best_overtop * 0.18, 0.12) * delta * 18.0
		_slosh_velocity.y += minf(best_overtop * 0.14, 0.10) * delta * 14.0

	var spring_acc: Vector2 = (target_slosh - _slosh_offset) * 28.0 - _slosh_velocity * 5.8
	_slosh_velocity += spring_acc * delta
	_slosh_offset = (_slosh_offset + _slosh_velocity * delta).clamp(Vector2(-0.032, -0.032), Vector2(0.032, 0.032))

	var ang_agitation: float = clampf(boat.angular_velocity.length() * 0.35, 0.0, 0.55)
	var breach_agitation: float = clampf(best_overtop * 1.45, 0.0, 1.0)
	var target_agitation: float = maxf(ang_agitation * clampf(water_level * 2.0, 0.0, 1.0), breach_agitation)
	var agi_rate: float = 8.0 if target_agitation > _agitation else 2.2
	_agitation = lerpf(_agitation, target_agitation, 1.0 - exp(-agi_rate * delta))

	_update_splash_particles(best_overtop, best_probe_local)
	_queue_wave_impact(delta, best_overtop, best_probe_local)
	_update_deck_water_visuals()
	_update_audio(best_overtop, best_probe_local)


func _update_splash_particles(best_overtop: float, best_probe_local: Vector3) -> void:
	if _splash_particles == null or _splash_process_mat == null:
		return

	var active_overtop: float = best_overtop
	var origin_local: Vector3 = best_probe_local
	if _debug_splash_timer > 0.0 and active_overtop <= 0.04:
		active_overtop = 0.38
		origin_local = _debug_splash_origin

	if active_overtop > 0.04:
		_splash_particles.position = origin_local + Vector3(0.0, 0.08, 0.0)
		var inward_dir: Vector3 = (COCKPIT_CENTER_LOCAL - origin_local)
		inward_dir.y = 0.0
		inward_dir = inward_dir.normalized() if inward_dir.length_squared() > 0.001 else Vector3(0.0, 0.0, 1.0)
		var emit_dir := (inward_dir + Vector3(0.0, 0.62, 0.22)).normalized()
		_splash_process_mat.direction = emit_dir
		_splash_particles.amount_ratio = clampf(active_overtop * 2.2, 0.25, 1.0)
		_splash_particles.emitting = true
	else:
		_splash_particles.emitting = false


func _queue_wave_impact(delta: float, best_overtop: float, best_probe_local: Vector3) -> void:
	if best_overtop <= 0.08 or boat == null:
		return
	var strength: float = clampf((best_overtop - 0.08) / 0.45, 0.0, 1.0)
	var inward_local: Vector3 = (COCKPIT_CENTER_LOCAL - best_probe_local)
	inward_local.y = -0.35
	inward_local = inward_local.normalized()

	var lin_mag: float = minf(160.0 * strength * delta, 160.0 * delta)
	_pending_linear_impulse += (boat.global_basis * inward_local) * lin_mag

	var roll_sign: float = -1.0 if best_probe_local.x >= -0.025 else 1.0
	var pitch_sign: float = -1.0 if best_probe_local.z < 0.0 else 0.45
	var torque_mag: float = minf(240.0 * strength * delta, 240.0 * delta)
	_pending_torque_impulse += boat.global_basis.z * (roll_sign * torque_mag * 0.72)
	_pending_torque_impulse += boat.global_basis.x * (pitch_sign * torque_mag * 0.52)


func _update_deck_water_visuals() -> void:
	if _deck_water_mesh == null or _deck_water_mat == null:
		return
	_deck_water_mesh.visible = water_level > 0.008
	_deck_water_mat.set_shader_parameter("fill_ratio", water_level)
	_deck_water_mat.set_shader_parameter("wave_time", _wave_time)
	_deck_water_mat.set_shader_parameter("agitation", _agitation)
	_deck_water_mat.set_shader_parameter("slosh_tilt", _slosh_offset)


func _update_audio(best_overtop: float, best_probe_local: Vector3) -> void:
	var underwater: bool = water_atmosphere != null and water_atmosphere.get("is_underwater") == true

	if _splash_audio != null and _splash_audio.stream != null:
		if not underwater and best_overtop > 0.07 and _splash_cooldown <= 0.0:
			_splash_audio.position = best_probe_local + Vector3(0.0, 0.1, 0.0)
			_splash_audio.pitch_scale = _rng.randf_range(0.86, 1.14)
			var vol_t: float = clampf((best_overtop - 0.07) / 0.45, 0.0, 1.0)
			_splash_audio.volume_db = lerpf(-16.0, -5.5, vol_t)
			_splash_audio.play()
			_splash_cooldown = splash_audio_cooldown

	if _slosh_audio != null and _slosh_audio.stream != null:
		if not underwater and water_level > 0.04:
			if not _slosh_audio.playing:
				_slosh_audio.play()
			var slosh_t: float = clampf(water_level * (0.45 + 0.55 * _agitation), 0.0, 1.0)
			_slosh_audio.volume_db = lerpf(-30.0, -14.5, slosh_t)
		elif _slosh_audio.playing:
			_slosh_audio.stop()


func get_water_level() -> float:
	return water_level


func get_water_weight_force() -> float:
	return water_level * max_water_weight_force


func get_water_weight_local_offset() -> Vector3:
	return Vector3(
		clampf(-0.025 + _slosh_offset.x * 10.0, -0.45, 0.40),
		0.14,
		clampf(1.35 + _slosh_offset.y * 12.0, 0.35, 2.25)
	)


func get_drag_multiplier() -> float:
	return 1.0 + water_level * max_extra_drag_ratio


func consume_wave_impact_impulse() -> Dictionary:
	var result := {
		"linear": _pending_linear_impulse,
		"torque": _pending_torque_impulse,
	}
	_pending_linear_impulse = Vector3.ZERO
	_pending_torque_impulse = Vector3.ZERO
	return result


func inject_debug_wave(amount: float = 0.45) -> void:
	water_level = clampf(water_level + maxf(amount, 0.0), 0.0, 1.0)
	_agitation = 1.0
	_debug_splash_timer = 0.65
	_debug_splash_origin = Vector3(0.67 if _rng.randf() >= 0.5 else -0.72, 0.44, -1.65)
	_slosh_velocity += Vector2(_rng.randf_range(-0.08, 0.08), 0.09)
	_last_emitted_level = water_level
	water_level_changed.emit(water_level)
	_update_deck_water_visuals()

	var underwater: bool = water_atmosphere != null and water_atmosphere.get("is_underwater") == true
	if not underwater and _splash_audio != null and _splash_audio.stream != null:
		_splash_audio.position = _debug_splash_origin
		_splash_audio.pitch_scale = _rng.randf_range(0.92, 1.08)
		_splash_audio.volume_db = -6.5
		_splash_audio.play()
		_splash_cooldown = splash_audio_cooldown


func drain_immediately() -> void:
	water_level = 0.0
	_agitation = 0.0
	_slosh_offset = Vector2.ZERO
	_slosh_velocity = Vector2.ZERO
	_debug_splash_timer = 0.0
	_pending_linear_impulse = Vector3.ZERO
	_pending_torque_impulse = Vector3.ZERO
	if _splash_particles != null:
		_splash_particles.emitting = false
	if _slosh_audio != null and _slosh_audio.playing:
		_slosh_audio.stop()
	_last_emitted_level = 0.0
	water_level_changed.emit(0.0)
	_update_deck_water_visuals()
