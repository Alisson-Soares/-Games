extends Node3D
class_name PredatorTraces

# Unseen predator design invariants:
# 1. Never render a full creature mesh.
# 2. Never chase, attack, damage, or kill the player.
# 3. Auto-activate only from Mission 3 onward, or when explicitly simulated via Debug.

enum TraceType {
	DISTANT_SHADOW,
	DEEP_LIGHT,
	UNKNOWN_SOUND,
	BOAT_NUDGE,
}

signal trace_triggered(trace_type: int, world_origin: Vector3)

@export var diver: Node3D
@export var boat: RigidBody3D
@export var camera_controller: Node3D
@export var bioluminescent_school: Node3D
@export var cable_cut_manager: Node
@export var seabed: Node3D

@export_group("Activation & Timing")
@export var min_mission_for_predator: int = 3
@export var min_trace_interval: float = 24.0
@export var max_trace_interval: float = 42.0
@export var shadow_min_distance: float = 24.0
@export var shadow_max_distance: float = 34.0
@export var deep_light_distance: float = 24.0

var _shadow_veil: MeshInstance3D
var _shadow_mat: StandardMaterial3D
var _deep_light_root: Node3D
var _deep_light_mesh: MeshInstance3D
var _deep_light_mat: StandardMaterial3D
var _deep_omni_light: OmniLight3D
var _predator_audio: AudioStreamPlayer3D
var _boat_bump_audio: AudioStreamPlayer3D

var _rng := RandomNumberGenerator.new()
var _next_trace_timer: float = 18.0
var _debug_cycle_index: int = 0

var _shadow_active: bool = false
var _shadow_timer: float = 0.0
var _shadow_duration: float = 8.5
var _shadow_start: Vector3 = Vector3.ZERO
var _shadow_end: Vector3 = Vector3.ZERO

var _deep_light_active: bool = false
var _deep_light_timer: float = 0.0
var _deep_light_duration: float = 9.0
var _deep_light_start: Vector3 = Vector3.ZERO
var _deep_light_drift: Vector3 = Vector3.ZERO


func _ready() -> void:
	_rng.randomize()
	if diver == null:
		diver = get_node_or_null("../Diver") as Node3D
	if boat == null:
		boat = get_node_or_null("../Boat") as RigidBody3D
	if camera_controller == null:
		camera_controller = get_node_or_null("../CameraRig") as Node3D
	if bioluminescent_school == null:
		bioluminescent_school = get_node_or_null("../BioluminescentSchool") as Node3D
	if cable_cut_manager == null:
		cable_cut_manager = get_node_or_null("../CableCutManager")
	if seabed == null:
		seabed = get_node_or_null("../Seabed") as Node3D

	_setup_shadow_veil()
	_setup_deep_light()
	_setup_audio()

	if cable_cut_manager != null and cable_cut_manager.has_signal("cable_cut_executed"):
		if not cable_cut_manager.cable_cut_executed.is_connected(_on_cable_cut_executed):
			cable_cut_manager.cable_cut_executed.connect(_on_cable_cut_executed)

	_next_trace_timer = _rng.randf_range(min_trace_interval, max_trace_interval)


func _setup_shadow_veil() -> void:
	_shadow_veil = get_node_or_null("ShadowVeil") as MeshInstance3D
	if _shadow_veil == null:
		_shadow_veil = MeshInstance3D.new()
		_shadow_veil.name = "ShadowVeil"
		add_child(_shadow_veil)

	_shadow_mat = StandardMaterial3D.new()
	_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shadow_mat.albedo_color = Color(0.01, 0.03, 0.045, 0.0)

	var veil_mesh := SphereMesh.new()
	veil_mesh.radius = 1.0
	veil_mesh.height = 2.0
	veil_mesh.radial_segments = 16
	veil_mesh.rings = 8
	veil_mesh.material = _shadow_mat

	_shadow_veil.mesh = veil_mesh
	_shadow_veil.scale = Vector3(14.0, 2.8, 3.2)
	_shadow_veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow_veil.visible = false


func _setup_deep_light() -> void:
	_deep_light_root = get_node_or_null("DeepLightRoot") as Node3D
	if _deep_light_root == null:
		_deep_light_root = Node3D.new()
		_deep_light_root.name = "DeepLightRoot"
		add_child(_deep_light_root)

	_deep_light_mesh = _deep_light_root.get_node_or_null("DeepLightMesh") as MeshInstance3D
	if _deep_light_mesh == null:
		_deep_light_mesh = MeshInstance3D.new()
		_deep_light_mesh.name = "DeepLightMesh"
		_deep_light_root.add_child(_deep_light_mesh)

	_deep_light_mat = StandardMaterial3D.new()
	_deep_light_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_deep_light_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_deep_light_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_deep_light_mat.albedo_color = Color(0.32, 0.78, 0.96, 0.0)

	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 0.65
	orb_mesh.height = 1.3
	orb_mesh.radial_segments = 12
	orb_mesh.rings = 6
	orb_mesh.material = _deep_light_mat
	_deep_light_mesh.mesh = orb_mesh

	_deep_omni_light = _deep_light_root.get_node_or_null("DeepOmniLight") as OmniLight3D
	if _deep_omni_light == null:
		_deep_omni_light = OmniLight3D.new()
		_deep_omni_light.name = "DeepOmniLight"
		_deep_light_root.add_child(_deep_omni_light)

	_deep_omni_light.light_color = Color(0.32, 0.72, 0.95, 1.0)
	_deep_omni_light.light_energy = 0.0
	_deep_omni_light.omni_range = 26.0
	_deep_light_root.visible = false


func _setup_audio() -> void:
	_predator_audio = get_node_or_null("PredatorAudio") as AudioStreamPlayer3D
	if _predator_audio == null:
		_predator_audio = AudioStreamPlayer3D.new()
		_predator_audio.name = "PredatorAudio"
		add_child(_predator_audio)
	_predator_audio.stream = ProceduralSFX.create_predator_distant_call()
	_predator_audio.max_distance = 130.0
	_predator_audio.unit_size = 14.0
	_predator_audio.volume_db = -3.0

	_boat_bump_audio = get_node_or_null("BoatBumpAudio") as AudioStreamPlayer3D
	if _boat_bump_audio == null:
		_boat_bump_audio = AudioStreamPlayer3D.new()
		_boat_bump_audio.name = "BoatBumpAudio"
		add_child(_boat_bump_audio)
	_boat_bump_audio.stream = ProceduralSFX.create_predator_hull_thump()
	_boat_bump_audio.max_distance = 90.0
	_boat_bump_audio.unit_size = 10.0
	_boat_bump_audio.volume_db = -2.0


func is_predator_active() -> bool:
	var settings: Node = get_node_or_null("/root/GameSettings")
	if settings == null:
		return false
	if settings.has_method("get_predator_debug_enabled") and settings.get_predator_debug_enabled() == true:
		return true
	if settings.has_method("get_mission_number"):
		return int(settings.get_mission_number()) >= min_mission_for_predator
	return false


func arm_early_debug_trace(delay_sec: float = 4.5) -> void:
	_next_trace_timer = minf(_next_trace_timer, maxf(delay_sec, 0.5))


func trigger_debug_trace() -> String:
	var step_idx: int = _debug_cycle_index % 4
	_debug_cycle_index += 1

	match step_idx:
		0:
			_trigger_distant_shadow(true)
			_trigger_unknown_sound(true)
			return "vulto distante + som desconhecido"
		1:
			_trigger_deep_light(true)
			_trigger_unknown_sound(true)
			return "luz descendo no fundo + som"
		2:
			_trigger_boat_nudge(true)
			_trigger_unknown_sound(true)
			return "interação sutil no barco + fuga do cardume"
		_:
			_trigger_distant_shadow(true)
			_trigger_deep_light(true)
			_trigger_unknown_sound(true)
			return "vulto ao longe + luz no fundo"


func _physics_process(delta: float) -> void:
	_update_shadow_veil(delta)
	_update_deep_light(delta)

	if not is_predator_active():
		return

	_next_trace_timer -= delta
	if _next_trace_timer <= 0.0:
		_next_trace_timer = _rng.randf_range(min_trace_interval, max_trace_interval)
		_trigger_random_contextual_trace()


func _trigger_random_contextual_trace() -> void:
	var diver_submerged: bool = diver != null and diver.get("is_active") == true and diver.get("is_submerged") == true
	if diver_submerged:
		var roll: float = _rng.randf()
		if roll < 0.40:
			_trigger_distant_shadow(false)
			_trigger_unknown_sound(false)
		elif roll < 0.72:
			_trigger_deep_light(false)
			_trigger_unknown_sound(false)
		elif roll < 0.90:
			_trigger_unknown_sound(false)
		else:
			_trigger_boat_nudge(false)
			_trigger_unknown_sound(false)
	else:
		_trigger_boat_nudge(false)
		if _rng.randf() < 0.6:
			_trigger_unknown_sound(false)


func _on_cable_cut_executed() -> void:
	if not is_predator_active():
		return
	_trigger_unknown_sound(true)
	_trigger_boat_nudge(true)


func _trigger_distant_shadow(in_front_of_view: bool) -> void:
	var ref_pos: Vector3 = _get_reference_pos()
	var fwd: Vector3 = _get_view_forward_flat(in_front_of_view)
	var right_vec: Vector3 = Vector3(-fwd.z, 0.0, fwd.x).normalized()

	var dist: float = _rng.randf_range(shadow_min_distance, shadow_max_distance)
	var center_pos: Vector3 = ref_pos + fwd * dist
	center_pos.y = _clamp_trace_y(center_pos.x, center_pos.z, clampf(ref_pos.y - _rng.randf_range(1.5, 5.5), -42.0, -4.5))

	var side_sign: float = 1.0 if _rng.randf() > 0.5 else -1.0
	var half_span: float = 20.0
	_shadow_start = center_pos - right_vec * (half_span * side_sign)
	_shadow_end = center_pos + right_vec * (half_span * side_sign) + Vector3(0.0, -1.8, 0.0)
	_shadow_start.y = _clamp_trace_y(_shadow_start.x, _shadow_start.z, _shadow_start.y)
	_shadow_end.y = _clamp_trace_y(_shadow_end.x, _shadow_end.z, _shadow_end.y)

	_shadow_active = true
	_shadow_timer = 0.0
	_shadow_duration = 8.5

	if _shadow_veil != null:
		_shadow_veil.global_position = _shadow_start
		_shadow_veil.look_at(_shadow_end, Vector3.UP)
		_shadow_veil.rotate_object_local(Vector3.UP, PI * 0.5)
		_shadow_veil.visible = true

	_spook_school_from(center_pos)
	trace_triggered.emit(TraceType.DISTANT_SHADOW, center_pos)


func _trigger_deep_light(in_front_of_view: bool) -> void:
	var ref_pos: Vector3 = _get_reference_pos()
	var fwd: Vector3 = _get_view_forward_flat(in_front_of_view)
	var right_vec: Vector3 = Vector3(-fwd.z, 0.0, fwd.x).normalized()

	var side_offset: float = _rng.randf_range(-8.0, 8.0) if in_front_of_view else _rng.randf_range(-16.0, 16.0)
	var start_pos: Vector3 = ref_pos + fwd * deep_light_distance + right_vec * side_offset
	var base_y: float = minf(ref_pos.y - 10.0, -14.0)
	start_pos.y = _clamp_trace_y(start_pos.x, start_pos.z, base_y)

	_deep_light_start = start_pos
	_deep_light_drift = (right_vec * _rng.randf_range(-1.4, 1.4)) + Vector3(0.0, -2.2, 0.0)
	_deep_light_active = true
	_deep_light_timer = 0.0
	_deep_light_duration = 9.0

	if _deep_light_root != null:
		_deep_light_root.global_position = start_pos
		_deep_light_root.visible = true

	_spook_school_from(start_pos)
	trace_triggered.emit(TraceType.DEEP_LIGHT, start_pos)


func _trigger_unknown_sound(force_spook: bool) -> void:
	var ref_pos: Vector3 = _get_reference_pos()
	var angle: float = _rng.randf_range(0.0, TAU)
	var dist: float = _rng.randf_range(24.0, 38.0)
	var sound_pos := Vector3(
		ref_pos.x + cos(angle) * dist,
		minf(ref_pos.y - 6.0, -10.0),
		ref_pos.z + sin(angle) * dist
	)

	if _predator_audio != null and _predator_audio.stream != null:
		_predator_audio.global_position = sound_pos
		_predator_audio.pitch_scale = _rng.randf_range(0.84, 1.08)
		_predator_audio.volume_db = -2.5
		_predator_audio.play()

	if force_spook or _rng.randf() < 0.75:
		_spook_school_from(sound_pos)

	trace_triggered.emit(TraceType.UNKNOWN_SOUND, sound_pos)


func _trigger_boat_nudge(spook_school: bool) -> void:
	if boat == null:
		return

	var angle: float = _rng.randf_range(0.0, TAU)
	var dir_xz := Vector3(cos(angle), 0.0, sin(angle))
	if boat.has_method("apply_subtle_predator_nudge"):
		boat.apply_subtle_predator_nudge(dir_xz, _rng.randf_range(0.8, 1.15))

	if _boat_bump_audio != null and _boat_bump_audio.stream != null:
		_boat_bump_audio.global_position = boat.global_position + Vector3(0.0, -0.8, 0.0)
		_boat_bump_audio.pitch_scale = _rng.randf_range(0.88, 1.05)
		_boat_bump_audio.play()

	if spook_school:
		_spook_school_from(boat.global_position + dir_xz * 10.0 + Vector3(0.0, -5.0, 0.0))

	trace_triggered.emit(TraceType.BOAT_NUDGE, boat.global_position)


func _update_shadow_veil(delta: float) -> void:
	if not _shadow_active or _shadow_veil == null or _shadow_mat == null:
		return

	_shadow_timer += delta
	var u: float = clampf(_shadow_timer / maxf(_shadow_duration, 0.1), 0.0, 1.0)
	var veil_pos: Vector3 = _shadow_start.lerp(_shadow_end, u)

	# Keep the silhouette strictly distant so the predator body is never inspected closely.
	var ref_pos: Vector3 = _get_reference_pos()
	var away_from_player := Vector3(veil_pos.x - ref_pos.x, 0.0, veil_pos.z - ref_pos.z)
	var flat_dist: float = away_from_player.length()
	var proximity_fade: float = 1.0
	if flat_dist < 20.0:
		var push_dir: Vector3 = away_from_player.normalized() if flat_dist > 0.05 else Vector3.FORWARD
		veil_pos.x = ref_pos.x + push_dir.x * 20.0
		veil_pos.z = ref_pos.z + push_dir.z * 20.0
		proximity_fade = clampf((flat_dist - 12.0) / 8.0, 0.0, 1.0)

	_shadow_veil.global_position = veil_pos
	var envelope: float = sin(PI * u) * proximity_fade
	_shadow_mat.albedo_color = Color(0.01, 0.03, 0.045, clampf(envelope * 0.36, 0.0, 0.36))

	if u >= 1.0:
		_shadow_active = false
		_shadow_veil.visible = false
		_shadow_mat.albedo_color.a = 0.0


func _update_deep_light(delta: float) -> void:
	if not _deep_light_active or _deep_light_root == null:
		return

	_deep_light_timer += delta
	var u: float = clampf(_deep_light_timer / maxf(_deep_light_duration, 0.1), 0.0, 1.0)
	var next_pos: Vector3 = _deep_light_start + _deep_light_drift * _deep_light_timer
	next_pos.y = _clamp_trace_y(next_pos.x, next_pos.z, next_pos.y)
	_deep_light_root.global_position = next_pos

	var flicker: float = 0.8 + 0.2 * sin(_deep_light_timer * 3.1)
	var envelope: float = pow(sin(PI * u), 0.8) * flicker
	if _deep_omni_light != null:
		_deep_omni_light.light_energy = 3.8 * envelope
	if _deep_light_mat != null:
		_deep_light_mat.albedo_color = Color(0.32, 0.78, 0.96, clampf(envelope * 0.82, 0.0, 0.85))

	if u >= 1.0:
		_deep_light_active = false
		_deep_light_root.visible = false
		if _deep_omni_light != null:
			_deep_omni_light.light_energy = 0.0


func _spook_school_from(stimulus_pos: Vector3) -> void:
	if bioluminescent_school != null and bioluminescent_school.has_method("trigger_flee"):
		bioluminescent_school.trigger_flee(stimulus_pos)


func _get_reference_pos() -> Vector3:
	if diver != null and diver.get("is_active") == true:
		return diver.global_position
	if boat != null:
		return boat.global_position
	return global_position


func _get_view_forward_flat(prefer_camera_forward: bool) -> Vector3:
	if prefer_camera_forward and camera_controller != null:
		var cam := camera_controller.get_node_or_null("Camera3D") as Camera3D
		if cam != null:
			var cam_fwd := -cam.global_basis.z
			cam_fwd.y = 0.0
			if cam_fwd.length_squared() > 0.001:
				return cam_fwd.normalized()

	var yaw: float = _rng.randf_range(0.0, TAU)
	return Vector3(cos(yaw), 0.0, sin(yaw))


func _clamp_trace_y(wx: float, wz: float, desired_y: float) -> float:
	var min_y: float = -75.0
	if seabed != null and seabed.has_method("get_height_at"):
		min_y = float(seabed.get_height_at(wx, wz)) + 1.8
	return clampf(desired_y, min_y, -3.5)
