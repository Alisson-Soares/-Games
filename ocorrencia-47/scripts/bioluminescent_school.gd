extends Node3D
class_name BioluminescentSchool

enum SchoolState {
	CALM,
	FLEEING,
	REGROUPING,
}

signal school_spooked(stimulus_pos: Vector3)
signal school_calmed()

@export var diver: Node3D
@export var ocean: Node3D
@export var seabed: Node3D
@export var fish_count: int = 64
@export var school_radius: float = 3.2
@export var calm_speed: float = 2.0
@export var flee_speed: float = 11.5
@export var flee_duration: float = 9.5
@export var regroup_duration: float = 4.5
@export var player_startle_radius: float = 2.4
@export var player_startle_speed: float = 3.4
@export var glow_color_a: Color = Color(0.24, 0.96, 0.92, 1.0)
@export var glow_color_b: Color = Color(0.42, 0.78, 1.0, 1.0)

var state: SchoolState = SchoolState.CALM

var _fish_multimesh_node: MultiMeshInstance3D
var _school_glow_light: OmniLight3D
var _school_audio: AudioStreamPlayer3D
var _multimesh: MultiMesh

var _home_pos: Vector3 = Vector3(4.5, -6.5, -4.5)
var _attractor: Vector3 = Vector3(4.5, -6.5, -4.5)
var _centroid: Vector3 = Vector3(4.5, -6.5, -4.5)
var _flee_origin: Vector3 = Vector3.ZERO
var _state_timer: float = 0.0
var _calm_grace_timer: float = 0.0
var _glow_intensity: float = 1.0
var _time: float = 0.0

var _fish_pos := PackedVector3Array()
var _fish_vel := PackedVector3Array()
var _fish_phase := PackedFloat32Array()
var _fish_color_mix := PackedFloat32Array()
var _fish_scale := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	if diver == null:
		diver = get_node_or_null("../Diver") as Node3D
	if ocean == null:
		ocean = get_node_or_null("../Ocean") as Node3D
	if seabed == null:
		seabed = get_node_or_null("../Seabed") as Node3D

	_fish_multimesh_node = get_node_or_null("FishMultiMesh") as MultiMeshInstance3D
	if _fish_multimesh_node == null:
		_fish_multimesh_node = MultiMeshInstance3D.new()
		_fish_multimesh_node.name = "FishMultiMesh"
		add_child(_fish_multimesh_node)

	_school_glow_light = get_node_or_null("SchoolGlowLight") as OmniLight3D
	if _school_glow_light == null:
		_school_glow_light = OmniLight3D.new()
		_school_glow_light.name = "SchoolGlowLight"
		_school_glow_light.light_color = Color(0.28, 0.95, 0.9, 1.0)
		_school_glow_light.omni_range = 12.0
		add_child(_school_glow_light)

	_school_audio = get_node_or_null("SchoolAudio") as AudioStreamPlayer3D
	if _school_audio == null:
		_school_audio = AudioStreamPlayer3D.new()
		_school_audio.name = "SchoolAudio"
		add_child(_school_audio)

	_school_audio.stream = ProceduralSFX.create_school_ambient_loop()
	_school_audio.max_distance = 45.0
	_school_audio.unit_size = 6.0
	_school_audio.volume_db = -7.0

	_home_pos = _clamp_underwater_pos(global_position, 3.0, 3.2)
	_attractor = _home_pos
	_centroid = _home_pos

	_setup_multimesh()
	_spawn_fish()
	_sync_multimesh_transforms()
	call_deferred("_reclamp_home_to_seabed")


func _reclamp_home_to_seabed() -> void:
	_home_pos = _clamp_underwater_pos(global_position, 3.0, 3.2)
	_attractor = _home_pos


func _setup_multimesh() -> void:
	var fish_mat := StandardMaterial3D.new()
	fish_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fish_mat.vertex_color_use_as_albedo = true
	fish_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fish_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fish_mat.no_depth_test = false

	var fish_mesh := CapsuleMesh.new()
	fish_mesh.radius = 0.035
	fish_mesh.height = 0.16
	fish_mesh.radial_segments = 6
	fish_mesh.rings = 1
	fish_mesh.material = fish_mat

	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.use_colors = true
	_multimesh.mesh = fish_mesh
	_multimesh.instance_count = maxi(fish_count, 1)

	_fish_multimesh_node.multimesh = _multimesh
	_fish_multimesh_node.extra_cull_margin = 28.0


func _spawn_fish() -> void:
	var count: int = maxi(fish_count, 1)
	_fish_pos.resize(count)
	_fish_vel.resize(count)
	_fish_phase.resize(count)
	_fish_color_mix.resize(count)
	_fish_scale.resize(count)

	for i in range(count):
		var angle: float = _rng.randf_range(0.0, TAU)
		var radial: float = _rng.randf_range(0.25, school_radius)
		var vert: float = _rng.randf_range(-school_radius * 0.42, school_radius * 0.42)
		var offset := Vector3(cos(angle) * radial, vert, sin(angle) * radial)
		_fish_pos[i] = _home_pos + offset
		var tangent := Vector3(-sin(angle), 0.0, cos(angle))
		_fish_vel[i] = tangent * calm_speed * _rng.randf_range(0.7, 1.25)
		_fish_phase[i] = _rng.randf_range(0.0, TAU)
		_fish_color_mix[i] = _rng.randf()
		_fish_scale[i] = _rng.randf_range(0.75, 1.35)


func get_centroid() -> Vector3:
	return _centroid


func get_state() -> SchoolState:
	return state


func trigger_flee(stimulus_world_pos: Vector3) -> void:
	# Silence cuts instantaneously when spooked, without revealing the cause.
	if _school_audio != null and _school_audio.playing:
		_school_audio.stop()

	state = SchoolState.FLEEING
	_state_timer = flee_duration
	_flee_origin = stimulus_world_pos

	var count: int = _fish_pos.size()
	for i in range(count):
		var away: Vector3 = _fish_pos[i] - _flee_origin
		if away.length_squared() < 0.04:
			away = Vector3(_rng.randf_range(-1.0, 1.0), -0.35, _rng.randf_range(-1.0, 1.0))
		away.y -= _rng.randf_range(0.15, 0.55)
		var dir: Vector3 = (away.normalized() + Vector3(
			_rng.randf_range(-0.35, 0.35),
			_rng.randf_range(-0.18, 0.12),
			_rng.randf_range(-0.35, 0.35)
		)).normalized()
		_fish_vel[i] = dir * flee_speed * _rng.randf_range(0.85, 1.3)

	school_spooked.emit(stimulus_world_pos)


func _physics_process(delta: float) -> void:
	_time += delta
	_calm_grace_timer = maxf(0.0, _calm_grace_timer - delta)

	var drift_offset := Vector3(
		sin(_time * 0.35) * 2.2,
		sin(_time * 0.52) * 0.75,
		cos(_time * 0.28) * 2.2
	)
	_attractor = _clamp_underwater_pos(_home_pos + drift_offset, 2.2, 2.2)

	match state:
		SchoolState.CALM:
			_glow_intensity = move_toward(_glow_intensity, 1.0, delta * 0.85)
			_update_calm_fish(delta)
			_check_player_stimulus()
		SchoolState.FLEEING:
			_state_timer -= delta
			_glow_intensity = move_toward(_glow_intensity, 0.0, delta * 1.45)
			if _school_audio != null and _school_audio.playing:
				_school_audio.stop()
			_update_fleeing_fish(delta)
			if _state_timer <= 0.0:
				state = SchoolState.REGROUPING
				_state_timer = regroup_duration
		SchoolState.REGROUPING:
			_state_timer -= delta
			_glow_intensity = move_toward(_glow_intensity, 0.65, delta * 0.22)
			if _school_audio != null and _school_audio.playing:
				_school_audio.stop()
			_update_regrouping_fish(delta)
			if _state_timer <= 0.0:
				state = SchoolState.CALM
				_calm_grace_timer = 3.0
				school_calmed.emit()

	_sync_multimesh_transforms()
	_update_light_and_audio()


func _update_calm_fish(delta: float) -> void:
	var count: int = _fish_pos.size()
	var sum_pos := Vector3.ZERO

	for i in range(count):
		var fish_pos: Vector3 = _fish_pos[i]
		var fish_vel: Vector3 = _fish_vel[i]
		var phase: float = _fish_phase[i]
		var to_center: Vector3 = _attractor - fish_pos
		var swirl_vec := Vector3(-to_center.z, sin(_time * 1.6 + phase) * 0.45, to_center.x)
		var swirl_dir: Vector3 = swirl_vec.normalized() if swirl_vec.length_squared() > 0.001 else Vector3.RIGHT
		var wobble := Vector3(
			sin(_time * 2.1 + phase) * 0.45,
			cos(_time * 1.7 + phase * 1.3) * 0.3,
			cos(_time * 1.9 + phase * 0.7) * 0.45
		)
		var desired_vel: Vector3 = to_center * 0.95 + swirl_dir * calm_speed + wobble
		if desired_vel.length() > calm_speed * 1.6:
			desired_vel = desired_vel.normalized() * (calm_speed * 1.6)

		fish_vel = fish_vel.lerp(desired_vel, 1.0 - exp(-3.8 * delta))
		fish_pos = _clamp_underwater_pos(fish_pos + fish_vel * delta, 0.8, 1.8)
		_fish_pos[i] = fish_pos
		_fish_vel[i] = fish_vel
		sum_pos += fish_pos

	if count > 0:
		_centroid = sum_pos / float(count)


func _update_fleeing_fish(delta: float) -> void:
	var count: int = _fish_pos.size()
	var sum_pos := Vector3.ZERO

	for i in range(count):
		var fish_pos: Vector3 = _fish_pos[i]
		var fish_vel: Vector3 = _fish_vel[i]
		var away: Vector3 = fish_pos - _flee_origin
		var away_dir: Vector3 = away.normalized() if away.length_squared() > 0.001 else Vector3.BACK
		var target_vel: Vector3 = away_dir * flee_speed
		fish_vel = fish_vel.lerp(target_vel, 1.0 - exp(-2.5 * delta))
		fish_vel *= exp(-0.18 * delta)
		fish_pos = _clamp_underwater_pos(fish_pos + fish_vel * delta, 0.6, 1.8)
		_fish_pos[i] = fish_pos
		_fish_vel[i] = fish_vel
		sum_pos += fish_pos

	if count > 0:
		_centroid = sum_pos / float(count)


func _update_regrouping_fish(delta: float) -> void:
	var count: int = _fish_pos.size()
	var sum_pos := Vector3.ZERO

	for i in range(count):
		var fish_pos: Vector3 = _fish_pos[i]
		var fish_vel: Vector3 = _fish_vel[i]
		var phase: float = _fish_phase[i]
		var to_home: Vector3 = _attractor - fish_pos
		var dir: Vector3 = to_home.normalized() if to_home.length_squared() > 0.01 else Vector3.ZERO
		var target_vel: Vector3 = dir * (calm_speed * 1.9) + Vector3(
			sin(_time * 1.5 + phase) * 0.4,
			0.0,
			cos(_time * 1.5 + phase) * 0.4
		)
		fish_vel = fish_vel.lerp(target_vel, 1.0 - exp(-2.4 * delta))
		fish_pos = _clamp_underwater_pos(fish_pos + fish_vel * delta, 0.8, 1.8)
		_fish_pos[i] = fish_pos
		_fish_vel[i] = fish_vel
		sum_pos += fish_pos

	if count > 0:
		_centroid = sum_pos / float(count)


func _check_player_stimulus() -> void:
	if _calm_grace_timer > 0.0 or diver == null:
		return
	var diver_submerged: bool = diver.get("is_active") == true and diver.get("is_submerged") == true
	if not diver_submerged:
		return
	var dist_to_diver: float = diver.global_position.distance_to(_centroid)
	if dist_to_diver > player_startle_radius:
		return
	if diver is CharacterBody3D:
		var diver_body := diver as CharacterBody3D
		if diver_body.velocity.length() >= player_startle_speed:
			trigger_flee(diver.global_position)


func _sync_multimesh_transforms() -> void:
	if _multimesh == null:
		return

	var parent_inv: Transform3D = global_transform.affine_inverse()
	var count: int = _fish_pos.size()
	for i in range(count):
		var world_p: Vector3 = _fish_pos[i]
		var vel: Vector3 = _fish_vel[i]
		var fish_basis := Basis.IDENTITY
		if vel.length_squared() > 0.01:
			var fwd: Vector3 = vel.normalized()
			var up_ref: Vector3 = Vector3.UP if absf(fwd.y) < 0.94 else Vector3.RIGHT
			var right_vec: Vector3 = up_ref.cross(fwd).normalized()
			var up_vec: Vector3 = fwd.cross(right_vec).normalized()
			# CapsuleMesh height axis is +Y; align capsule Y with swimming direction
			fish_basis = Basis(right_vec, fwd, -up_vec)

		var fish_scale: float = _fish_scale[i]
		var fish_xform := Transform3D(fish_basis.scaled(Vector3.ONE * fish_scale), parent_inv * world_p)
		_multimesh.set_instance_transform(i, fish_xform)

		var pulse: float = 0.78 + 0.22 * sin(_time * 3.4 + _fish_phase[i])
		var base_col: Color = glow_color_a.lerp(glow_color_b, _fish_color_mix[i])
		var alpha_val: float = clampf(_glow_intensity * pulse, 0.0, 1.0)
		var lit_col := Color(
			base_col.r * alpha_val,
			base_col.g * alpha_val,
			base_col.b * alpha_val,
			alpha_val
		)
		_multimesh.set_instance_color(i, lit_col)


func _update_light_and_audio() -> void:
	if _school_glow_light != null:
		_school_glow_light.global_position = _centroid
		_school_glow_light.light_energy = 2.6 * _glow_intensity
		_school_glow_light.visible = _glow_intensity > 0.01

	if _school_audio == null or _school_audio.stream == null:
		return
	_school_audio.global_position = _centroid
	var diver_submerged: bool = diver != null and diver.get("is_active") == true and diver.get("is_submerged") == true
	var should_play_audio: bool = state == SchoolState.CALM and diver_submerged and _glow_intensity > 0.25
	if should_play_audio:
		if not _school_audio.playing:
			_school_audio.play()
	elif _school_audio.playing:
		_school_audio.stop()


func _clamp_underwater_pos(world_pos: Vector3, min_above_floor: float, min_below_surface: float) -> Vector3:
	var clamped_pos: Vector3 = world_pos
	var water_y: float = 0.0
	if ocean != null and ocean.has_method("get_wave_height"):
		water_y = float(ocean.get_wave_height(clamped_pos.x, clamped_pos.z))
	var max_y: float = water_y - min_below_surface

	var min_y: float = -40.0
	if seabed != null and seabed.has_method("get_height_at"):
		min_y = float(seabed.get_height_at(clamped_pos.x, clamped_pos.z)) + min_above_floor

	if min_y > max_y:
		clamped_pos.y = max_y
	else:
		clamped_pos.y = clampf(clamped_pos.y, min_y, max_y)
	return clamped_pos
