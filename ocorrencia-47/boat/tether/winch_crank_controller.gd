class_name WinchCrankController
extends Node3D
## Manivela manual ao lado do carretel: malha procedural fallback, trava de catraca e minigame estilo Dredge.

signal crank_session_started(target_name: String)
signal crank_session_ended(reason: StringName)
signal crank_jammed(duration: float)
signal crank_cut_cable_blocked()
signal feedback_requested(message: String, is_error: bool)

const TRACK_INNER: int = 0
const TRACK_OUTER: int = 1
const MIN_BLOCK_GAP_RAD: float = 0.50

@export var simplified_hold_mode: bool = false
@export_range(0.4, 2.5, 0.05) var manual_base_haul_speed: float = 1.05
@export_range(1.0, 3.0, 0.05) var manual_max_haul_speed: float = 2.15
@export_range(0.5, 1.0, 0.05) var jam_duration_seconds: float = 0.72
@export_range(0.0, 15.0, 0.5) var jam_fear_gain: float = 2.8
@export var crank_gear_ratio: float = 1.0
@export var pointer_base_speed_rad: float = 2.45
@export var pointer_max_speed_rad: float = 3.65
@export var max_interaction_distance: float = 2.65

var _reel: TetherReel = null
var _boat: Boat = null
var _player: Player = null
var _psicose: PsicoseManager = null

var _crank_pivot: Node3D = null
var _crank_visual_mesh: MeshInstance3D = null
var _crank_rest_transform: Transform3D = Transform3D.IDENTITY
var _using_model_part: bool = false
var _visual_resolved: bool = false

var _crank_area: Area3D = null
var _bodies_inside: Array[Node3D] = []

var _active: bool = false
var _simplified_hold_active: bool = false
var _pointer_angle: float = 0.0
var _active_track: int = TRACK_OUTER
var _jam_timer: float = 0.0
var _jam_recoil_rad: float = 0.0
var _momentum: float = 0.0
var _initial_haul_distance: float = 1.0
var _target_name: String = ""
var _last_spool_rad: float = 0.0
var _ratchet_accum_rad: float = 0.0
var _free_spin_timer: float = 0.0
var _free_spin_rad: float = 0.0
var _last_jammed_block_idx: int = -1
var _last_jammed_track: int = -1

var _inner_blocks: Array[Vector2] = []
var _outer_blocks: Array[Vector2] = []
var _rng := RandomNumberGenerator.new()

var _audio_player: AudioStreamPlayer3D = null
var _ratchet_stream: AudioStreamWAV = null
var _jam_stream: AudioStreamWAV = null
var _cut_stream: AudioStreamWAV = null


func _ready() -> void:
	_rng.randomize()
	if _reel == null and get_parent() is TetherReel:
		_reel = get_parent() as TetherReel
	_boat = _resolve_boat()
	_setup_crank_area()
	_ensure_crank_visual()
	_setup_audio()


func setup(reel: TetherReel) -> void:
	_reel = reel
	_boat = _resolve_boat()
	_ensure_crank_visual()


func invalidate_visual_cache() -> void:
	_visual_resolved = false
	_crank_visual_mesh = null
	_using_model_part = false
	_ensure_crank_visual()


func is_active() -> bool:
	return _active


func is_player_in_area(target_player: Node3D = null) -> bool:
	if _crank_area == null or not _crank_area.monitoring:
		return false
	if target_player != null:
		return _bodies_inside.has(target_player) or _crank_area.overlaps_body(target_player)
	for body: Node3D in _bodies_inside:
		if is_instance_valid(body) and body.is_in_group(&"player"):
			return true
	return false


func get_crank_world_position() -> Vector3:
	if _crank_pivot != null and is_instance_valid(_crank_pivot) and _crank_pivot.is_inside_tree():
		return _crank_pivot.global_position
	if _crank_visual_mesh != null and is_instance_valid(_crank_visual_mesh) and _crank_visual_mesh.is_inside_tree():
		return _crank_visual_mesh.global_position
	return global_position + Vector3(-0.42, 0.0, 0.0)


func is_cable_cut(psicose: PsicoseManager = null) -> bool:
	var resolved: PsicoseManager = _resolve_psicose(psicose)
	if resolved == null or resolved.cable_cut_manager == null:
		return false
	return resolved.cable_cut_manager.has_cut_occurred


func can_start_crank(psicose: PsicoseManager = null) -> bool:
	if is_cable_cut(psicose):
		return false
	if _reel == null or not is_instance_valid(_reel):
		return false
	if not _reel.is_attached_to_heavy_target():
		return false
	var motor: WinchMotorController = _reel.get_motor_controller()
	if motor != null and not motor.motor_broken:
		return false
	return true


func handle_interact(player: Player, psicose: PsicoseManager = null) -> bool:
	if is_cable_cut(psicose):
		_trigger_cut_cable_block()
		return false

	if _active:
		if not simplified_hold_mode:
			cancel_crank(&"toggle_close")
		return true

	if player == null or not is_instance_valid(player):
		return false
	if player.state_machine == null or player.state_machine.get_main_state() != PlayerStateMachine.MainState.WALKING:
		return false
	if _reel == null or not is_instance_valid(_reel) or not _reel.is_attached_to_heavy_target():
		return false

	var motor: WinchMotorController = _reel.get_motor_controller()
	if motor != null and not motor.motor_broken:
		if not _reel.is_winching_heavy():
			_reel.start_heavy_winch()
		return false

	_player = player
	_psicose = _resolve_psicose(psicose)

	var target: RescueTarget = _reel.get_attached_heavy_target() if _reel != null else null
	_target_name = target.get_display_name() if target != null else LocalizationManager.t("objectives.targets.default_heavy_object")
	_initial_haul_distance = maxf(_reel.get_heavy_target_distance() if _reel != null else 1.0, 1.0)
	_active = true
	_pointer_angle = 0.0
	_active_track = TRACK_OUTER
	_jam_timer = 0.0
	_jam_recoil_rad = 0.0
	_momentum = 0.0
	_ratchet_accum_rad = 0.0
	_last_jammed_block_idx = -1
	_last_jammed_track = -1
	_generate_track_blocks(_compute_stress_factor())

	if _reel != null:
		_last_spool_rad = _reel.get_spool_rotation_radians()
		_reel.set_manual_crank_active(true)

	crank_session_started.emit(_target_name)
	return true


func set_simplified_hold_active(held: bool, player: Player = null, psicose: PsicoseManager = null) -> void:
	if not simplified_hold_mode:
		_simplified_hold_active = false
		return

	if held:
		if is_cable_cut(psicose):
			if not _simplified_hold_active:
				_trigger_cut_cable_block()
			_simplified_hold_active = false
			return
		if not can_start_crank(psicose):
			_simplified_hold_active = false
			if _active:
				cancel_crank(&"motor_ok")
			return
		_simplified_hold_active = true
		if not _active and player != null:
			handle_interact(player, psicose)
	else:
		_simplified_hold_active = false
		if _active:
			cancel_crank(&"hold_released")


func switch_track() -> void:
	if not _active or simplified_hold_mode:
		return
	_active_track = TRACK_INNER if _active_track == TRACK_OUTER else TRACK_OUTER
	_last_jammed_block_idx = -1
	_last_jammed_track = -1
	_play_sound(_ratchet_stream, 1.28, -11.0)


func cancel_crank(reason: StringName = &"cancelled") -> void:
	var was_active: bool = _active
	_active = false
	_simplified_hold_active = false
	_jam_timer = 0.0
	_jam_recoil_rad = 0.0
	_momentum = 0.0
	_last_jammed_block_idx = -1
	_last_jammed_track = -1

	if _reel != null and is_instance_valid(_reel):
		if _reel.is_attached_to_heavy_target():
			_reel.engage_ratchet_lock()
		elif _reel.get_haul_mode() == TetherReel.HaulMode.MANUAL_CRANK:
			_reel.set_manual_crank_active(false)

	if was_active:
		if reason != &"completed" and reason != &"cable_cut":
			_play_sound(_ratchet_stream, 0.85, -7.0)
			if reason == &"escape":
				feedback_requested.emit(LocalizationManager.t("winch.feedback.crank_ratchet_locked"), false)
		crank_session_ended.emit(reason)


func notify_cable_cut() -> void:
	if _active:
		cancel_crank(&"cable_cut")
	_trigger_cut_cable_block()


func set_simplified_hold_mode(enabled: bool) -> void:
	if simplified_hold_mode == enabled:
		return
	simplified_hold_mode = enabled
	if _active:
		cancel_crank(&"mode_changed")


func sync_visual_from_spool(spool_rotation_rad: float) -> void:
	_last_spool_rad = spool_rotation_rad
	_apply_crank_rotation()


func get_minigame_state() -> Dictionary:
	var rem_dist: float = 0.0
	var haul_progress: float = 0.0
	if _reel != null and is_instance_valid(_reel) and _reel.is_attached_to_heavy_target():
		rem_dist = _reel.get_heavy_target_distance()
		haul_progress = clampf(1.0 - (rem_dist / maxf(_initial_haul_distance, 0.5)), 0.0, 1.0)
	var stress: float = _compute_stress_factor()
	var sway := Vector2.ZERO
	if _boat != null and is_instance_valid(_boat):
		var max_sway: float = lerpf(1.5, 6.0, stress)
		sway.x = clampf(_boat.rotation.x * 16.0, -max_sway, max_sway)
		sway.y = clampf(_boat.rotation.z * 16.0, -max_sway, max_sway)
	return {
		"active": _active,
		"pointer_angle": _pointer_angle,
		"active_track": _active_track,
		"jam_timer": _jam_timer,
		"jam_duration": maxf(jam_duration_seconds, 0.1),
		"momentum": _momentum,
		"haul_progress": haul_progress,
		"remaining_distance": rem_dist,
		"target_name": _target_name,
		"inner_blocks": _inner_blocks,
		"outer_blocks": _outer_blocks,
		"sway_offset": sway,
		"stress_factor": stress,
		"simplified_hold": simplified_hold_mode,
	}


func _input(event: InputEvent) -> void:
	if not _active or simplified_hold_mode:
		return
	if event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		if not kev.pressed or kev.echo:
			return
		var pk: Key = kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode
		if pk == KEY_ESCAPE:
			cancel_crank(&"escape")
			if is_inside_tree():
				get_viewport().set_input_as_handled()
			return
		if pk == KEY_SPACE:
			switch_track()
			if is_inside_tree():
				get_viewport().set_input_as_handled()
			return
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			switch_track()
			if is_inside_tree():
				get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if _free_spin_timer > 0.0:
		_free_spin_timer = maxf(_free_spin_timer - delta, 0.0)
		_free_spin_rad = wrapf(_free_spin_rad + delta * 14.0 * (_free_spin_timer / 0.55), 0.0, TAU)
		_apply_crank_rotation()
	elif not is_zero_approx(_free_spin_rad):
		_free_spin_rad = move_toward(_free_spin_rad, 0.0, delta * 3.0)
		_apply_crank_rotation()

	if not _active:
		return

	if is_cable_cut(_psicose):
		notify_cable_cut()
		return
	if _reel == null or not is_instance_valid(_reel) or not _reel.is_attached_to_heavy_target():
		cancel_crank(&"completed")
		return
	if _player == null or not is_instance_valid(_player) or _player.is_dead:
		cancel_crank(&"player_invalid")
		return
	if _player.state_machine == null or _player.state_machine.get_main_state() != PlayerStateMachine.MainState.WALKING:
		cancel_crank(&"left_walking")
		return
	if _player.global_position.distance_to(get_crank_world_position()) > max_interaction_distance:
		cancel_crank(&"out_of_range")
		return

	if simplified_hold_mode:
		if not _simplified_hold_active:
			cancel_crank(&"hold_released")
			return
		var simple_speed: float = manual_base_haul_speed * 1.15
		var still_attached: bool = _reel.step_manual_heavy_haul(delta, simple_speed)
		_ratchet_accum_rad += delta * simple_speed * 1.25
		if _ratchet_accum_rad >= 0.75:
			_ratchet_accum_rad = fmod(_ratchet_accum_rad, 0.75)
			_play_sound(_ratchet_stream, 1.0, -12.0)
		if not still_attached:
			cancel_crank(&"completed")
		return

	# Modo minigame estilo Dredge.
	if _jam_timer > 0.0:
		_jam_timer = maxf(_jam_timer - delta, 0.0)
		_jam_recoil_rad = lerpf(_jam_recoil_rad, 0.0, minf(delta * 8.0, 1.0))
		_apply_crank_rotation()
		if _jam_timer <= 0.0:
			_jam_recoil_rad = 0.0
			_nudge_pointer_past_block()
			_apply_crank_rotation()
		return

	var stress: float = _compute_stress_factor()
	var pointer_speed: float = lerpf(pointer_base_speed_rad, pointer_max_speed_rad, _momentum * 0.65 + stress * 0.35)
	_pointer_angle = fposmod(_pointer_angle + pointer_speed * delta, TAU)

	var hit_idx: int = _find_hit_block_index(_active_track, _pointer_angle)
	if hit_idx != -1 and (hit_idx != _last_jammed_block_idx or _active_track != _last_jammed_track):
		_trigger_jam(hit_idx)
		return

	_momentum = minf(_momentum + delta * 0.45, 1.0)
	var haul_speed: float = lerpf(manual_base_haul_speed, manual_max_haul_speed, _momentum)
	var still_attached: bool = _reel.step_manual_heavy_haul(delta, haul_speed)

	_ratchet_accum_rad += pointer_speed * delta
	if _ratchet_accum_rad >= 0.75:
		_ratchet_accum_rad = fmod(_ratchet_accum_rad, 0.75)
		_play_sound(_ratchet_stream, lerpf(0.95, 1.25, _momentum), -12.0)

	if not still_attached:
		cancel_crank(&"completed")


func _trigger_jam(block_idx: int) -> void:
	_last_jammed_block_idx = block_idx
	_last_jammed_track = _active_track
	_jam_timer = maxf(jam_duration_seconds, 0.5)
	_momentum = 0.0
	_jam_recoil_rad = -0.32
	_apply_crank_rotation()
	_play_sound(_jam_stream, 1.0, -5.0)
	var resolved_psicose: PsicoseManager = _resolve_psicose(_psicose)
	if resolved_psicose != null and jam_fear_gain > 0.0:
		resolved_psicose.add_fear(jam_fear_gain)
	crank_jammed.emit(_jam_timer)
	feedback_requested.emit(LocalizationManager.t("winch.feedback.crank_jammed"), true)


func _nudge_pointer_past_block() -> void:
	var blocks: Array[Vector2] = _inner_blocks if _active_track == TRACK_INNER else _outer_blocks
	if _last_jammed_block_idx >= 0 and _last_jammed_block_idx < blocks.size():
		var blk: Vector2 = blocks[_last_jammed_block_idx]
		_pointer_angle = fposmod(blk.y + 0.05, TAU)
	_last_jammed_block_idx = -1
	_last_jammed_track = -1


func _trigger_cut_cable_block() -> void:
	_free_spin_timer = 0.55
	_play_sound(_cut_stream, 1.0, -6.5)
	crank_cut_cable_blocked.emit()
	feedback_requested.emit(LocalizationManager.t("winch.feedback.crank_cut_cable"), true)


func _generate_track_blocks(stress: float) -> void:
	_inner_blocks.clear()
	_outer_blocks.clear()
	var count: int = 4 if stress >= 0.45 else 3
	var slot_span: float = (TAU - 0.55) / float(count)
	var base_arc_len: float = lerpf(0.46, 0.68, stress)
	var cursor: float = 0.42

	for i: int in range(count):
		var start_ang: float = cursor + _rng.randf_range(0.04, 0.14)
		var max_allowed: float = minf(base_arc_len, slot_span - MIN_BLOCK_GAP_RAD)
		var end_ang: float = minf(start_ang + maxf(max_allowed, 0.28), TAU - 0.18)
		if end_ang > start_ang + 0.15:
			var blk := Vector2(start_ang, end_ang)
			if (i % 2) == 0:
				_outer_blocks.append(blk)
			else:
				_inner_blocks.append(blk)
		cursor += slot_span


func _find_hit_block_index(track: int, angle: float) -> int:
	var blocks: Array[Vector2] = _inner_blocks if track == TRACK_INNER else _outer_blocks
	for i: int in range(blocks.size()):
		var blk: Vector2 = blocks[i]
		if angle >= blk.x and angle <= blk.y:
			return i
	return -1


func _compute_stress_factor() -> float:
	var fear_norm: float = 0.0
	var resolved_psicose: PsicoseManager = _resolve_psicose(_psicose)
	if resolved_psicose != null:
		fear_norm = clampf(resolved_psicose.get_fear() / 100.0, 0.0, 1.0)

	var wave_norm: float = 0.0
	if _boat != null and is_instance_valid(_boat):
		wave_norm = clampf((absf(_boat.rotation.x) + absf(_boat.rotation.z)) / 0.35, 0.0, 1.0)

	var depth_norm: float = 0.0
	if _reel != null and is_instance_valid(_reel) and _reel.is_attached_to_heavy_target():
		var target: RescueTarget = _reel.get_attached_heavy_target()
		if target != null:
			depth_norm = clampf(absf(target.global_position.y) / 35.0, 0.0, 1.0)

	return clampf(fear_norm * 0.45 + wave_norm * 0.30 + depth_norm * 0.25, 0.0, 1.0)


func _ensure_crank_visual() -> void:
	if _visual_resolved:
		return
	if _boat == null:
		_boat = _resolve_boat()

	var model_part: MeshInstance3D = _boat.find_visual_part("manivela_dragagem") if _boat != null else null
	if model_part != null and is_instance_valid(model_part):
		_crank_visual_mesh = model_part
		_crank_rest_transform = model_part.transform
		_using_model_part = true
		_visual_resolved = true
		if _crank_pivot != null:
			_crank_pivot.visible = false
		return

	_using_model_part = false
	if _crank_pivot == null:
		_crank_pivot = Node3D.new()
		_crank_pivot.name = "manivela_dragagem"
		_crank_pivot.position = Vector3(-0.42, 0.0, 0.0)
		add_child(_crank_pivot)

		var steel_mat := StandardMaterial3D.new()
		steel_mat.albedo_color = Color(0.28, 0.31, 0.34, 1.0)
		steel_mat.metallic = 0.65
		steel_mat.roughness = 0.52

		var grip_mat := StandardMaterial3D.new()
		grip_mat.albedo_color = Color(0.46, 0.31, 0.19, 1.0)
		grip_mat.roughness = 0.78

		var gear := MeshInstance3D.new()
		gear.name = "RatchetGear"
		var gear_cyl := CylinderMesh.new()
		gear_cyl.top_radius = 0.085
		gear_cyl.bottom_radius = 0.085
		gear_cyl.height = 0.03
		gear_cyl.radial_segments = 10
		gear.mesh = gear_cyl
		gear.rotation = Vector3(0.0, 0.0, PI * 0.5)
		gear.position = Vector3(0.04, 0.0, 0.0)
		gear.material_override = steel_mat
		_crank_pivot.add_child(gear)

		var collar := MeshInstance3D.new()
		collar.name = "CrankCollar"
		var collar_cyl := CylinderMesh.new()
		collar_cyl.top_radius = 0.032
		collar_cyl.bottom_radius = 0.032
		collar_cyl.height = 0.09
		collar_cyl.radial_segments = 8
		collar.mesh = collar_cyl
		collar.rotation = Vector3(0.0, 0.0, PI * 0.5)
		collar.material_override = steel_mat
		_crank_pivot.add_child(collar)

		var arm := MeshInstance3D.new()
		arm.name = "CrankArm"
		var arm_box := BoxMesh.new()
		arm_box.size = Vector3(0.028, 0.27, 0.042)
		arm.mesh = arm_box
		arm.position = Vector3(-0.02, 0.12, 0.0)
		arm.material_override = steel_mat
		_crank_pivot.add_child(arm)

		var handle := MeshInstance3D.new()
		handle.name = "CrankHandle"
		var handle_cyl := CylinderMesh.new()
		handle_cyl.top_radius = 0.022
		handle_cyl.bottom_radius = 0.022
		handle_cyl.height = 0.11
		handle_cyl.radial_segments = 8
		handle.mesh = handle_cyl
		handle.rotation = Vector3(0.0, 0.0, PI * 0.5)
		handle.position = Vector3(-0.08, 0.24, 0.0)
		handle.material_override = grip_mat
		_crank_pivot.add_child(handle)

		_crank_rest_transform = _crank_pivot.transform
	else:
		_crank_pivot.visible = true
	_visual_resolved = true


func _apply_crank_rotation() -> void:
	_ensure_crank_visual()
	var total_angle: float = _last_spool_rad * crank_gear_ratio + _jam_recoil_rad + _free_spin_rad
	var rot_xform := Transform3D(Basis(Vector3.RIGHT, total_angle), Vector3.ZERO)
	if _using_model_part and _crank_visual_mesh != null and is_instance_valid(_crank_visual_mesh):
		_crank_visual_mesh.transform = _crank_rest_transform * rot_xform
	elif _crank_pivot != null and is_instance_valid(_crank_pivot):
		_crank_pivot.transform = _crank_rest_transform * rot_xform


func _setup_crank_area() -> void:
	if _crank_area != null:
		return
	_crank_area = Area3D.new()
	_crank_area.name = "WinchCrankArea"
	_crank_area.add_to_group(&"boat_winch_crank")
	_crank_area.collision_layer = 0
	_crank_area.collision_mask = 1
	_crank_area.monitoring = true
	_crank_area.monitorable = false

	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = Vector3(1.45, 1.85, 1.45)
	col.shape = box
	col.position = Vector3(-0.42, -0.2, 0.15)
	_crank_area.add_child(col)
	add_child(_crank_area)

	_crank_area.body_entered.connect(_on_area_body_entered)
	_crank_area.body_exited.connect(_on_area_body_exited)


func _on_area_body_entered(body: Node3D) -> void:
	if body == null or not body.is_in_group(&"player"):
		return
	if not _bodies_inside.has(body):
		_bodies_inside.append(body)


func _on_area_body_exited(body: Node3D) -> void:
	if body == null:
		return
	if _bodies_inside.has(body):
		_bodies_inside.erase(body)


func _resolve_boat() -> Boat:
	var current: Node = get_parent()
	while current != null:
		if current is Boat:
			return current as Boat
		current = current.get_parent()
	if is_inside_tree():
		return get_tree().get_first_node_in_group(&"boat") as Boat
	return null


func _resolve_psicose(explicit_psicose: PsicoseManager) -> PsicoseManager:
	if explicit_psicose != null and is_instance_valid(explicit_psicose):
		return explicit_psicose
	if is_inside_tree():
		var scene_root: Node = get_tree().current_scene
		if scene_root != null:
			return scene_root.get_node_or_null(NodePath("Psicose")) as PsicoseManager
	return null


func _setup_audio() -> void:
	if _audio_player != null:
		return
	_audio_player = AudioStreamPlayer3D.new()
	_audio_player.name = "CrankAudio"
	if AudioServer.get_bus_index(&"SFX") != -1:
		_audio_player.bus = &"SFX"
	_audio_player.unit_size = 4.5
	_audio_player.max_distance = 22.0
	add_child(_audio_player)
	_ratchet_stream = _build_ratchet_click_wav()
	_jam_stream = _build_jam_clank_wav()
	_cut_stream = _build_free_spin_wav()


func _play_sound(stream: AudioStreamWAV, pitch: float = 1.0, vol_db: float = -8.0) -> void:
	if _audio_player == null or stream == null:
		return
	_audio_player.stream = stream
	_audio_player.pitch_scale = pitch
	_audio_player.volume_db = vol_db
	_audio_player.play()


func _build_ratchet_click_wav() -> AudioStreamWAV:
	var sample_rate: int = 22050
	var sample_count: int = int(float(sample_rate) * 0.045)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i: int in range(sample_count):
		var t: float = float(i) / float(sample_rate)
		var env: float = exp(-t * 110.0)
		var ping: float = (sin(TAU * 1350.0 * t) * 0.55 + sin(TAU * 2420.0 * t) * 0.35) * env * 0.70
		var s: int = clampi(int(round(ping * 32767.0)), -32767, 32767)
		data[i * 2] = s & 0xFF
		data[i * 2 + 1] = (s >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = data
	return wav


func _build_jam_clank_wav() -> AudioStreamWAV:
	var sample_rate: int = 22050
	var sample_count: int = int(float(sample_rate) * 0.22)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 47123
	for i: int in range(sample_count):
		var t: float = float(i) / float(sample_rate)
		var env: float = exp(-t * 22.0)
		var thud: float = sin(TAU * lerpf(240.0, 72.0, clampf(t / 0.14, 0.0, 1.0)) * t) * 0.65
		var clang: float = rng.randf_range(-1.0, 1.0) * exp(-t * 42.0) * 0.45
		var sample: float = (thud + clang) * env * 0.85
		var s: int = clampi(int(round(sample * 32767.0)), -32767, 32767)
		data[i * 2] = s & 0xFF
		data[i * 2 + 1] = (s >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = data
	return wav


func _build_free_spin_wav() -> AudioStreamWAV:
	var sample_rate: int = 22050
	var sample_count: int = int(float(sample_rate) * 0.28)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i: int in range(sample_count):
		var t: float = float(i) / float(sample_rate)
		var clicks: float = pow(maxf(sin(TAU * 18.0 * t), 0.0), 8.0)
		var sample: float = sin(TAU * 920.0 * t) * clicks * exp(-t * 4.5) * 0.45
		var s: int = clampi(int(round(sample * 32767.0)), -32767, 32767)
		data[i * 2] = s & 0xFF
		data[i * 2 + 1] = (s >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = data
	return wav
