class_name TetherReel
extends Node3D
## Carretel elástico estável ativado exclusivamente pelo CollisionShape3D de TetherWinchArea.

signal player_entered_reel(player_body: Node3D)
signal player_exited_reel(player_body: Node3D)
signal heavy_target_attached(target: RescueTarget)
signal heavy_target_winch_started(target: RescueTarget)
signal heavy_target_rescued(target: RescueTarget)
signal heavy_target_detached(target: RescueTarget, reason: StringName)
signal rope_snapped(target: RescueTarget, raw_distance: float, max_length_at_snap: float)
signal dredge_state_changed(new_state: DredgeState, old_state: DredgeState)

enum AttachmentMode {
	DETACHED = 0,
	PLAYER = 1,
	HEAVY_TARGET = 2,
}

enum DredgeState {
	IDLE = 0,
	PAYING_OUT = 1,
	HAULING = 2,
	RESISTANCE = 3,
	COMPLETE = 4,
}

enum LineVisualState {
	SLACK = 0,
	TAUT = 1,
	HAULING = 2,
	LOCKED = 3,
}

enum HaulMode {
	NONE = 0,
	ELECTRIC_AUTO = 1,
	MANUAL_CRANK = 2,
	EMERGENCY_PLAYER = 3,
}

const ROPE_NODE_COUNT: int = 17
const ROPE_SIDES: int = 4
const COIL_STEPS_PER_TURN: int = 12
const COIL_REBUILD_EPSILON_TURNS: float = 0.015

@export var max_length: float = 25.0
@export var yellow_threshold: float = 0.50
@export var red_threshold: float = 0.95
@export var elastic_stiffness: float = 10.0
@export var rope_radius: float = 0.014

@export_group("Spool Geometry")
@export var spool_inner_width: float = 0.36
@export var turn_spacing: float = 0.030
@export var layer_spacing: float = 0.026
@export var base_layer_radius: float = 0.041

@export_group("Rope Colors")
@export var base_rope_color: Color = Color(0.74, 0.72, 0.65, 1.0)
@export var yellow_rope_color: Color = Color(0.98, 0.85, 0.12, 1.0)
@export var red_rope_color: Color = Color(0.95, 0.12, 0.10, 1.0)

@export_group("Heavy Winch")
@export var heavy_winch_speed: float = 3.2
@export var heavy_winch_arrival_distance: float = 0.85

@export_group("Snap / Rupture")
@export_range(0.95, 1.05, 0.005) var heavy_target_snap_ratio: float = 0.995

@export_group("Dredging & Hauling")
@export var hook_clip_local_offset: Vector3 = Vector3(0.0, -0.11, 0.0)
@export var hook_rope_eye_local_offset: Vector3 = Vector3(0.0, 0.135, 0.0)
@export var player_hook_lead_offset: float = 0.24
@export_range(-0.5, 0.95, 0.05) var player_hook_view_dot_threshold: float = 0.25
@export var hauling_acceleration: float = 3.4
@export var load_damping: float = 5.5
@export_range(0.1, 2.0, 0.05) var max_pull_tension: float = 1.0
@export_range(0.0, 0.92, 0.02) var resistance_factor: float = 0.55
@export_range(0.0, 0.95, 0.02) var seabed_breakaway_resistance: float = 0.78
@export var seabed_breakaway_height: float = 1.4
@export var haul_hull_clearance: float = 0.65
@export var haul_gunwale_lift_margin: float = 0.45
@export_range(0.2, 0.98, 0.02) var vibration_tension_threshold: float = 0.60
@export_range(0.0, 0.04, 0.001) var vibration_amplitude: float = 0.012
@export var vibration_frequency: float = 36.0
@export var complete_state_hold_seconds: float = 1.25

@export_group("Boat Load Reaction")
@export_range(0.0, 10.0, 0.1) var boat_reaction_max_roll_deg: float = 4.2
@export_range(0.0, 6.0, 0.1) var boat_reaction_max_pitch_deg: float = 2.0
@export_range(0.0, 0.35, 0.01) var boat_reaction_max_yaw_rate: float = 0.12
@export_range(0.0, 0.12, 0.005) var boat_reaction_max_heave: float = 0.055

@onready var coil_pivot: Node3D = $CoilPivot as Node3D
@onready var spool_coil: MeshInstance3D = $CoilPivot/SpoolCoil as MeshInstance3D
@onready var anchor_point: Marker3D = $AnchorPoint as Marker3D
@onready var rope_mesh: MeshInstance3D = $RopeMesh as MeshInstance3D
@onready var interaction_area: Area3D = $TetherWinchArea as Area3D
@onready var activation_shape: CollisionShape3D = $TetherWinchArea/CollisionShape3D as CollisionShape3D

var _bodies_inside: Array[Node3D] = []

var is_linked: bool = false
var current_length: float = 0.0
var stretch_ratio: float = 0.0
var current_color: Color = Color(0.74, 0.72, 0.65, 1.0)
var turns_per_layer: int = 11

var _rope_immediate_mesh: ImmediateMesh = null
var _spool_immediate_mesh: ImmediateMesh = null
var _rope_material: StandardMaterial3D = null
var _spool_material: StandardMaterial3D = null

var _layer_radii: PackedFloat32Array = PackedFloat32Array()
var _layer_turn_lengths: PackedFloat32Array = PackedFloat32Array()
var _layer_turns: PackedFloat32Array = PackedFloat32Array()
var _total_stored_length: float = 0.0
var _total_turns: float = 0.0
var _remaining_length: float = 0.0
var _remaining_turns: float = 0.0
var _active_layers: int = 0
var _spool_rotation_radians: float = 0.0
var _last_built_turns: float = -1.0

var attachment_mode: AttachmentMode = AttachmentMode.DETACHED
var haul_mode: HaulMode = HaulMode.NONE
var attached_heavy_target: RescueTarget = null
var is_winching_heavy_target: bool = false
var _ratchet_locked_length: float = -1.0
var _emergency_heavy_speed: float = -1.0
var _is_emergency_heavy_haul: bool = false
var _motor_controller: WinchMotorController = null
var _crank_controller: WinchCrankController = null

var dredge_state: DredgeState = DredgeState.IDLE
var line_visual_state: LineVisualState = LineVisualState.SLACK
var dredge_tension: float = 0.0
var line_speed: float = 0.0
var resistance_intensity: float = 0.0

var _rope_points: PackedVector3Array = PackedVector3Array()
var _attach_target: Node3D = null
var _player_attach_target: Node3D = null
var _boat: Boat = null
var _rescued_stow_count: int = 0

var _drum_mesh: MeshInstance3D = null
var _drum_rest_transform: Transform3D = Transform3D.IDENTITY
var _hook_mesh: MeshInstance3D = null
var _hook_rest_transform: Transform3D = Transform3D.IDENTITY
var _visual_cache_resolved: bool = false
var _spool_exit_local: Vector3 = Vector3(0.0, 0.0, -0.055)

var _haul_velocity: Vector3 = Vector3.ZERO
var _haul_elapsed: float = 0.0
var _haul_start_y: float = 0.0
var _haul_stage: int = 0
var _prev_deployed_length: float = 0.0
var _vibration_phase: float = 0.0
var _complete_timer: float = 0.0
var _is_snapping: bool = false
var _snap_audio_player: AudioStreamPlayer3D = null
var _snap_audio_stream: AudioStreamWAV = null


func _ready() -> void:
	current_color = base_rope_color
	_boat = _resolve_boat()
	_setup_activation_area()

	_rope_immediate_mesh = ImmediateMesh.new()
	_rope_material = StandardMaterial3D.new()
	_rope_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rope_material.roughness = 1.0
	_rope_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rope_material.albedo_color = base_rope_color

	if rope_mesh != null:
		rope_mesh.mesh = _rope_immediate_mesh
		rope_mesh.material_override = _rope_material
		rope_mesh.top_level = true
		rope_mesh.global_transform = Transform3D.IDENTITY
		rope_mesh.visible = false

	_spool_immediate_mesh = ImmediateMesh.new()
	_spool_material = StandardMaterial3D.new()
	_spool_material.roughness = 0.85
	_spool_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_spool_material.albedo_color = base_rope_color

	if spool_coil != null:
		spool_coil.mesh = _spool_immediate_mesh
		spool_coil.material_override = _spool_material
		spool_coil.scale = Vector3.ONE

	if coil_pivot != null:
		coil_pivot.scale = Vector3.ONE

	_build_spool_capacity()
	_ensure_visual_parts_cached()
	_ensure_winch_controllers()
	_setup_snap_audio()
	_reset_rope_chain()
	set_linked(false)


func _ensure_winch_controllers() -> void:
	if _motor_controller == null or not is_instance_valid(_motor_controller):
		_motor_controller = get_node_or_null(NodePath("WinchMotorController")) as WinchMotorController
		if _motor_controller == null:
			_motor_controller = WinchMotorController.new()
			_motor_controller.name = "WinchMotorController"
			add_child(_motor_controller)
	_motor_controller.setup(self)

	if _crank_controller == null or not is_instance_valid(_crank_controller):
		_crank_controller = get_node_or_null(NodePath("WinchCrankController")) as WinchCrankController
		if _crank_controller == null:
			_crank_controller = WinchCrankController.new()
			_crank_controller.name = "WinchCrankController"
			add_child(_crank_controller)
	_crank_controller.setup(self)


func get_motor_controller() -> WinchMotorController:
	if _motor_controller == null or not is_instance_valid(_motor_controller):
		_ensure_winch_controllers()
	return _motor_controller


func get_crank_controller() -> WinchCrankController:
	if _crank_controller == null or not is_instance_valid(_crank_controller):
		_ensure_winch_controllers()
	return _crank_controller


func _process(delta: float) -> void:
	if not is_linked and attachment_mode != AttachmentMode.HEAVY_TARGET:
		_restore_hook_pose()
		return
	var live_attach: Vector3 = Vector3.ZERO
	if attachment_mode == AttachmentMode.HEAVY_TARGET:
		if attached_heavy_target == null or not is_instance_valid(attached_heavy_target):
			_restore_hook_pose()
			return
		live_attach = attached_heavy_target.get_tether_attach_global_position()
	elif _attach_target != null and is_instance_valid(_attach_target):
		live_attach = _attach_target.global_position
	else:
		_restore_hook_pose()
		return

	var eff_tension: float = _get_effective_tension()
	if eff_tension >= vibration_tension_threshold:
		_vibration_phase = wrapf(_vibration_phase + delta * vibration_frequency * TAU, 0.0, TAU)
	else:
		_vibration_phase = 0.0

	var live_anchor: Vector3 = get_anchor_global_position()
	_rope_points = _build_guided_rope_points(live_anchor, live_attach)
	_redraw_deployed_rope()


func _physics_process(delta: float) -> void:
	if _complete_timer > 0.0:
		_complete_timer = maxf(_complete_timer - delta, 0.0)
		if _complete_timer <= 0.0 and dredge_state == DredgeState.COMPLETE:
			_set_dredge_state(DredgeState.IDLE)

	if attachment_mode != AttachmentMode.HEAVY_TARGET:
		return
	if attached_heavy_target == null or not is_instance_valid(attached_heavy_target):
		force_release_all(&"target_invalid")
		return

	# Checagem determinística pré-clamp: se a distância bruta atingiu o limite máximo, estoura imediatamente.
	if _check_heavy_target_snap_pre_clamp():
		return

	if is_winching_heavy_target and haul_mode == HaulMode.ELECTRIC_AUTO:
		_step_heavy_haul(delta, _emergency_heavy_speed)
	elif haul_mode == HaulMode.MANUAL_CRANK:
		# Conduzido exclusivamente por WinchCrankController._physics_process().
		return
	else:
		_clear_boat_load_reaction()
		var passive_attach: Vector3 = attached_heavy_target.get_tether_attach_global_position()
		if _ratchet_locked_length > 0.0:
			var anchor_pos: Vector3 = get_anchor_global_position()
			var to_target: Vector3 = passive_attach - anchor_pos
			var raw_dist: float = to_target.length()
			if raw_dist > _ratchet_locked_length + 0.02 and raw_dist > 0.001:
				var attach_offset: Vector3 = passive_attach - attached_heavy_target.global_position
				var clamped_attach: Vector3 = anchor_pos + (to_target / raw_dist) * _ratchet_locked_length
				var next_origin: Vector3 = clamped_attach - attach_offset
				if _boat != null:
					next_origin = _enforce_hull_and_cabin_clearance(next_origin, attach_offset)
				attached_heavy_target.global_position = next_origin
				passive_attach = attached_heavy_target.get_tether_attach_global_position()
			_step_rope_simulation_internal(passive_attach, delta)
			line_visual_state = LineVisualState.LOCKED
			if dredge_state != DredgeState.COMPLETE:
				_set_dredge_state(DredgeState.IDLE)
		else:
			_step_rope_simulation_internal(passive_attach, delta)
			if dredge_state != DredgeState.COMPLETE:
				if absf(line_speed) > 0.12:
					_set_dredge_state(DredgeState.PAYING_OUT if line_speed > 0.0 else DredgeState.HAULING)
				elif stretch_ratio >= 0.88:
					_set_dredge_state(DredgeState.RESISTANCE)
				else:
					_set_dredge_state(DredgeState.IDLE)
				_update_line_visual_state()


func set_player_attach_target(target_node: Node3D) -> void:
	_player_attach_target = target_node
	if attachment_mode != AttachmentMode.HEAVY_TARGET:
		_attach_target = target_node


func set_attach_target(target_node: Node3D) -> void:
	set_player_attach_target(target_node)


func attach_to_heavy_target(target: RescueTarget) -> bool:
	if target == null or not is_instance_valid(target) or not target.can_attach_tether():
		return false
	if attachment_mode == AttachmentMode.HEAVY_TARGET and attached_heavy_target != null and attached_heavy_target != target:
		return false

	attachment_mode = AttachmentMode.HEAVY_TARGET
	haul_mode = HaulMode.NONE
	_ratchet_locked_length = -1.0
	attached_heavy_target = target
	is_winching_heavy_target = false
	is_linked = true
	_haul_stage = 0
	_haul_start_y = target.global_position.y
	_attach_target = target.get_tether_attach_node()

	target.on_tether_attached(self)
	_step_rope_simulation_internal(target.get_tether_attach_global_position(), 0.0)
	heavy_target_attached.emit(target)
	return true


func start_heavy_winch() -> bool:
	if (
		attachment_mode != AttachmentMode.HEAVY_TARGET
		or attached_heavy_target == null
		or not is_instance_valid(attached_heavy_target)
		or is_winching_heavy_target
	):
		return false

	var motor: WinchMotorController = get_motor_controller()
	if motor != null and not motor.can_electric_deck_dredge():
		return false

	var resuming_haul: bool = attached_heavy_target.state == RescueTarget.TargetState.WINCHING
	is_winching_heavy_target = true
	haul_mode = HaulMode.ELECTRIC_AUTO
	_is_emergency_heavy_haul = false
	_emergency_heavy_speed = -1.0
	_ratchet_locked_length = -1.0
	_haul_velocity = Vector3.ZERO
	_haul_elapsed = 0.0
	if not resuming_haul:
		_haul_stage = 0
		_haul_start_y = attached_heavy_target.global_position.y
	_prev_deployed_length = current_length
	resistance_intensity = seabed_breakaway_resistance
	_set_dredge_state(DredgeState.RESISTANCE if seabed_breakaway_resistance >= 0.58 else DredgeState.HAULING)
	_update_line_visual_state()
	attached_heavy_target.on_winch_started()
	if motor != null:
		motor.on_deck_electric_haul_started()
	heavy_target_winch_started.emit(attached_heavy_target)
	return true


func start_emergency_heavy_winch(pull_speed: float) -> bool:
	if not is_attached_to_heavy_target():
		return false

	var resuming_haul: bool = attached_heavy_target.state == RescueTarget.TargetState.WINCHING
	is_winching_heavy_target = true
	haul_mode = HaulMode.ELECTRIC_AUTO
	_is_emergency_heavy_haul = true
	_emergency_heavy_speed = maxf(pull_speed, heavy_winch_speed)
	_ratchet_locked_length = -1.0
	_haul_velocity = Vector3.ZERO
	_haul_elapsed = 0.0
	if not resuming_haul:
		_haul_stage = 0
		_haul_start_y = attached_heavy_target.global_position.y
	_prev_deployed_length = current_length
	resistance_intensity = seabed_breakaway_resistance
	_set_dredge_state(DredgeState.HAULING)
	_update_line_visual_state()
	attached_heavy_target.on_winch_started()
	heavy_target_winch_started.emit(attached_heavy_target)
	return true


func step_manual_heavy_haul(delta: float, manual_speed: float) -> bool:
	if not is_attached_to_heavy_target():
		return false
	if attached_heavy_target.state != RescueTarget.TargetState.WINCHING:
		_haul_stage = 0
		_haul_start_y = attached_heavy_target.global_position.y
		_haul_velocity = Vector3.ZERO
		_haul_elapsed = 0.0
		attached_heavy_target.on_winch_started()
	is_winching_heavy_target = true
	haul_mode = HaulMode.MANUAL_CRANK
	_ratchet_locked_length = -1.0
	_step_heavy_haul(delta, maxf(manual_speed, 0.2))
	if is_attached_to_heavy_target():
		_ratchet_locked_length = current_length
		return true
	return false


func engage_ratchet_lock() -> float:
	var was_electric: bool = (haul_mode == HaulMode.ELECTRIC_AUTO)
	is_winching_heavy_target = false
	if haul_mode == HaulMode.ELECTRIC_AUTO or haul_mode == HaulMode.MANUAL_CRANK:
		haul_mode = HaulMode.NONE
	_haul_velocity = Vector3.ZERO
	_clear_boat_load_reaction()
	if was_electric and _motor_controller != null and is_instance_valid(_motor_controller):
		_motor_controller.on_deck_electric_haul_stopped()
	if is_attached_to_heavy_target():
		_ratchet_locked_length = maxf(current_length, heavy_winch_arrival_distance * 0.5)
		line_visual_state = LineVisualState.LOCKED
		if dredge_state != DredgeState.COMPLETE:
			_set_dredge_state(DredgeState.IDLE)
		return _ratchet_locked_length
	_ratchet_locked_length = -1.0
	return 0.0


func stop_electric_haul_with_ratchet() -> float:
	if haul_mode != HaulMode.ELECTRIC_AUTO and not is_winching_heavy_target:
		return _ratchet_locked_length
	return engage_ratchet_lock()


func set_manual_crank_active(active: bool) -> void:
	if active:
		if is_attached_to_heavy_target():
			haul_mode = HaulMode.MANUAL_CRANK
			is_winching_heavy_target = true
	else:
		if haul_mode == HaulMode.MANUAL_CRANK:
			engage_ratchet_lock()


func set_emergency_player_pull_active(active: bool) -> void:
	if active:
		if attachment_mode == AttachmentMode.PLAYER:
			haul_mode = HaulMode.EMERGENCY_PLAYER
			_set_dredge_state(DredgeState.HAULING)
			_update_line_visual_state()
	else:
		if haul_mode == HaulMode.EMERGENCY_PLAYER:
			haul_mode = HaulMode.NONE
			if dredge_state != DredgeState.COMPLETE:
				_set_dredge_state(DredgeState.IDLE)
			_update_line_visual_state()


func detach_heavy_target(reason: StringName = &"detached") -> void:
	force_release_all(reason)


func force_release_all(reason: StringName = &"reset") -> void:
	var prev_target: RescueTarget = attached_heavy_target
	var was_electric: bool = (haul_mode == HaulMode.ELECTRIC_AUTO)
	var was_emergency_heavy: bool = _is_emergency_heavy_haul
	attached_heavy_target = null
	is_winching_heavy_target = false
	attachment_mode = AttachmentMode.DETACHED
	haul_mode = HaulMode.NONE
	_is_emergency_heavy_haul = false
	_emergency_heavy_speed = -1.0
	_ratchet_locked_length = -1.0
	is_linked = false
	_attach_target = _player_attach_target
	_rope_points.clear()

	if _crank_controller != null and is_instance_valid(_crank_controller) and _crank_controller.is_active():
		_crank_controller.cancel_crank(reason)
	if _motor_controller != null and is_instance_valid(_motor_controller):
		if was_emergency_heavy:
			_motor_controller.on_emergency_heavy_haul_finished(false, reason)
		elif was_electric:
			_motor_controller.on_deck_electric_haul_stopped()
		if _motor_controller.is_emergency_pulling:
			_motor_controller.cancel_emergency_pull(reason)

	_reset_dredge_runtime_state(false)
	_update_spool_state_and_mesh(0.0, true)
	if rope_mesh != null:
		rope_mesh.visible = false
	if _rope_immediate_mesh != null:
		_rope_immediate_mesh.clear_surfaces()

	if prev_target != null and is_instance_valid(prev_target):
		prev_target.on_tether_released(reason)
		heavy_target_detached.emit(prev_target, reason)


func _check_heavy_target_snap_pre_clamp() -> bool:
	if _is_snapping or attachment_mode != AttachmentMode.HEAVY_TARGET:
		return false
	if attached_heavy_target == null or not is_instance_valid(attached_heavy_target):
		force_release_all(&"target_invalid")
		return true

	var limit: float = maxf(max_length, 0.1)
	var raw_dist: float = get_anchor_global_position().distance_to(
		attached_heavy_target.get_tether_attach_global_position()
	)
	if raw_dist >= limit * heavy_target_snap_ratio:
		_execute_heavy_target_snap(raw_dist)
		return true
	return false


func _execute_heavy_target_snap(raw_distance: float) -> void:
	if _is_snapping:
		return
	_is_snapping = true
	var snapped_target: RescueTarget = attached_heavy_target
	var snap_max_len: float = max_length
	var snap_pos: Vector3 = (
		snapped_target.get_tether_attach_global_position()
		if snapped_target != null and is_instance_valid(snapped_target)
		else get_anchor_global_position()
	)
	_play_rope_snap_sound(snap_pos)
	force_release_all(&"max_length_snap")
	rope_snapped.emit(snapped_target, raw_distance, snap_max_len)
	_is_snapping = false


func _setup_snap_audio() -> void:
	if _snap_audio_player != null:
		return
	_snap_audio_player = AudioStreamPlayer3D.new()
	_snap_audio_player.name = "RopeSnapAudio"
	if AudioServer.get_bus_index(&"SFX") != -1:
		_snap_audio_player.bus = &"SFX"
	_snap_audio_player.unit_size = 6.0
	_snap_audio_player.max_distance = 40.0
	_snap_audio_player.volume_db = -6.0
	add_child(_snap_audio_player)
	_snap_audio_stream = _build_rope_snap_wav()


func _play_rope_snap_sound(world_pos: Vector3) -> void:
	if _snap_audio_player == null or _snap_audio_stream == null:
		return
	if _snap_audio_player.is_inside_tree():
		_snap_audio_player.global_position = world_pos
	_snap_audio_player.stream = _snap_audio_stream
	_snap_audio_player.play()


func _build_rope_snap_wav() -> AudioStreamWAV:
	var sample_rate: int = 22050
	var duration_sec: float = 0.28
	var sample_count: int = int(float(sample_rate) * duration_sec)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 47004
	for i: int in range(sample_count):
		var t: float = float(i) / float(sample_rate)
		var env: float = exp(-t * 18.0)
		var twang_freq: float = lerpf(420.0, 95.0, clampf(t / 0.16, 0.0, 1.0))
		var twang: float = sin(TAU * twang_freq * t) * exp(-t * 12.0) * 0.55
		var crack: float = rng.randf_range(-1.0, 1.0) * exp(-t * 48.0) * 0.70
		var sample: float = (twang + crack) * maxf(env, 0.15) * 0.75
		var s: int = clampi(int(round(sample * 32767.0)), -32767, 32767)
		data[i * 2] = s & 0xFF
		data[i * 2 + 1] = (s >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = data
	return wav


func _complete_heavy_winch_rescue() -> void:
	var rescued_target: RescueTarget = attached_heavy_target
	var was_electric: bool = (haul_mode == HaulMode.ELECTRIC_AUTO)
	var was_emergency_heavy: bool = _is_emergency_heavy_haul
	attached_heavy_target = null
	is_winching_heavy_target = false
	attachment_mode = AttachmentMode.DETACHED
	haul_mode = HaulMode.NONE
	_is_emergency_heavy_haul = false
	_emergency_heavy_speed = -1.0
	_ratchet_locked_length = -1.0
	is_linked = false
	_attach_target = _player_attach_target

	if _crank_controller != null and is_instance_valid(_crank_controller) and _crank_controller.is_active():
		_crank_controller.cancel_crank(&"completed")
	if _motor_controller != null and is_instance_valid(_motor_controller):
		if was_emergency_heavy:
			_motor_controller.on_emergency_heavy_haul_finished(true, &"arrived")
		elif was_electric:
			_motor_controller.on_deck_electric_haul_stopped()

	_reset_dredge_runtime_state(true)
	_update_spool_state_and_mesh(0.0, true)
	if rope_mesh != null:
		rope_mesh.visible = false
	if _rope_immediate_mesh != null:
		_rope_immediate_mesh.clear_surfaces()

	if rescued_target != null and is_instance_valid(rescued_target):
		var stow_slot: int = _rescued_stow_count
		_rescued_stow_count += 1
		rescued_target.on_rescued(_boat, stow_slot)
		heavy_target_rescued.emit(rescued_target)


func is_attached_to_heavy_target() -> bool:
	return attachment_mode == AttachmentMode.HEAVY_TARGET and attached_heavy_target != null and is_instance_valid(attached_heavy_target)


func is_attached_to_player() -> bool:
	return attachment_mode == AttachmentMode.PLAYER and is_linked


func is_winching_heavy() -> bool:
	return is_attached_to_heavy_target() and is_winching_heavy_target


func is_electric_hauling() -> bool:
	return haul_mode == HaulMode.ELECTRIC_AUTO and is_attached_to_heavy_target() and is_winching_heavy_target


func get_attachment_mode() -> AttachmentMode:
	return attachment_mode


func get_attachment_mode_name() -> String:
	match attachment_mode:
		AttachmentMode.PLAYER:
			return "PLAYER"
		AttachmentMode.HEAVY_TARGET:
			return "HEAVY_TARGET"
		_:
			return "DETACHED"


func get_haul_mode() -> HaulMode:
	return haul_mode


func get_ratchet_locked_length() -> float:
	return _ratchet_locked_length


func get_attached_heavy_target() -> RescueTarget:
	if is_attached_to_heavy_target():
		return attached_heavy_target
	return null


func get_heavy_target_distance() -> float:
	if not is_attached_to_heavy_target():
		return 0.0
	return get_anchor_global_position().distance_to(attached_heavy_target.get_tether_attach_global_position())


func get_heavy_winch_pull_target_global_position() -> Vector3:
	return get_anchor_global_position() + Vector3(0.0, -0.15, 0.0)


func _setup_activation_area() -> void:
	if interaction_area == null:
		return
	interaction_area.monitoring = true
	interaction_area.monitorable = false
	if not interaction_area.body_entered.is_connected(_on_activation_body_entered):
		interaction_area.body_entered.connect(_on_activation_body_entered)
	if not interaction_area.body_exited.is_connected(_on_activation_body_exited):
		interaction_area.body_exited.connect(_on_activation_body_exited)


func _on_activation_body_entered(body: Node3D) -> void:
	if body == null or not body.is_in_group(&"player"):
		return
	if not _bodies_inside.has(body):
		_bodies_inside.append(body)
	player_entered_reel.emit(body)


func _on_activation_body_exited(body: Node3D) -> void:
	if body == null:
		return
	if _bodies_inside.has(body):
		_bodies_inside.erase(body)
	if body.is_in_group(&"player"):
		player_exited_reel.emit(body)


func get_activation_area() -> Area3D:
	return interaction_area


func get_activation_shape() -> CollisionShape3D:
	return activation_shape


func is_player_in_activation_shape(target_player: Node3D = null) -> bool:
	if interaction_area == null or not interaction_area.monitoring:
		return false
	if activation_shape == null or activation_shape.disabled or activation_shape.shape == null:
		return false
	if target_player != null:
		return _bodies_inside.has(target_player) or interaction_area.overlaps_body(target_player)
	for body: Node3D in _bodies_inside:
		if is_instance_valid(body) and body.is_in_group(&"player"):
			return true
	return false


func _resolve_boat() -> Boat:
	var current: Node = get_parent()
	while current != null:
		if current is Boat:
			return current as Boat
		current = current.get_parent()
	if is_inside_tree():
		return get_tree().get_first_node_in_group(&"boat") as Boat
	return null


func _build_spool_capacity() -> void:
	_layer_radii.clear()
	_layer_turn_lengths.clear()
	_layer_turns.clear()
	_total_stored_length = 0.0
	_total_turns = 0.0

	var usable_width: float = maxf(spool_inner_width - 2.0 * rope_radius, turn_spacing)
	turns_per_layer = maxi(1, int(floor(usable_width / maxf(turn_spacing, 0.005))))

	var target_total: float = maxf(max_length, 0.5)
	var layer_idx: int = 0

	while _total_stored_length < target_total - 0.001 and layer_idx < 32:
		var r: float = maxf(base_layer_radius + float(layer_idx) * maxf(layer_spacing, 0.005), 0.02)
		var turn_len: float = sqrt(pow(TAU * r, 2.0) + pow(turn_spacing, 2.0))
		var remaining_needed: float = target_total - _total_stored_length
		var max_layer_len: float = turn_len * float(turns_per_layer)
		var used_len: float = minf(remaining_needed, max_layer_len)
		var used_turns: float = used_len / maxf(turn_len, 0.001)

		_layer_radii.append(r)
		_layer_turn_lengths.append(turn_len)
		_layer_turns.append(used_turns)
		_total_stored_length += used_len
		_total_turns += used_turns
		layer_idx += 1

	_remaining_length = _total_stored_length
	_remaining_turns = _total_turns
	_active_layers = _layer_radii.size()
	_last_built_turns = -1.0


func evaluate_rope_color(ratio: float) -> Color:
	if ratio < yellow_threshold:
		return base_rope_color
	if ratio < red_threshold:
		var t: float = clampf(
			(ratio - yellow_threshold) / maxf(red_threshold - yellow_threshold, 0.001),
			0.0,
			1.0
		)
		return yellow_rope_color.lerp(red_rope_color, t)
	return red_rope_color


func set_max_length(new_max: float) -> void:
	max_length = clampf(new_max, 10.0, 120.0)
	_build_spool_capacity()
	if _check_heavy_target_snap_pre_clamp():
		return
	_update_spool_state_and_mesh(current_length, true)


func set_linked(linked: bool) -> void:
	if attachment_mode == AttachmentMode.HEAVY_TARGET:
		# Mantém o cabo preso ao objeto pesado mesmo quando o jogador transiciona de estado.
		return
	is_linked = linked
	if not linked:
		attachment_mode = AttachmentMode.DETACHED
		_reset_dredge_runtime_state(false)
		_update_spool_state_and_mesh(0.0, true)
		if rope_mesh != null:
			rope_mesh.visible = false
		if _rope_immediate_mesh != null:
			_rope_immediate_mesh.clear_surfaces()
	else:
		attachment_mode = AttachmentMode.PLAYER
		_complete_timer = 0.0
		if _player_attach_target != null and is_instance_valid(_player_attach_target):
			_attach_target = _player_attach_target
		_update_spool_state_and_mesh(current_length, true)


func get_reel_center_global_position() -> Vector3:
	return global_position


func get_anchor_global_position() -> Vector3:
	if anchor_point != null and is_inside_tree() and anchor_point.is_inside_tree():
		return anchor_point.global_position
	return _get_spool_exit_global_position()


func _get_spool_exit_global_position() -> Vector3:
	if is_inside_tree():
		return to_global(_spool_exit_local)
	return global_position + _spool_exit_local


func invalidate_visual_cache() -> void:
	_visual_cache_resolved = false
	_drum_mesh = null
	_hook_mesh = null
	_drum_rest_transform = Transform3D.IDENTITY
	_hook_rest_transform = Transform3D.IDENTITY
	_ensure_visual_parts_cached()
	if _crank_controller != null and is_instance_valid(_crank_controller):
		_crank_controller.invalidate_visual_cache()


func get_dredge_state() -> DredgeState:
	return dredge_state


func get_dredge_state_name() -> String:
	match dredge_state:
		DredgeState.PAYING_OUT:
			return "PAYING_OUT"
		DredgeState.HAULING:
			return "HAULING"
		DredgeState.RESISTANCE:
			return "RESISTANCE"
		DredgeState.COMPLETE:
			return "COMPLETE"
		_:
			return "IDLE"


func get_line_visual_state() -> LineVisualState:
	return line_visual_state


func get_line_visual_state_name() -> String:
	match line_visual_state:
		LineVisualState.TAUT:
			return "TAUT"
		LineVisualState.HAULING:
			return "HAULING"
		LineVisualState.LOCKED:
			return "LOCKED"
		_:
			return "SLACK"


func get_dredge_tension() -> float:
	return _get_effective_tension()


func get_line_speed() -> float:
	return line_speed


func get_debug_snapshot() -> Dictionary:
	var motor_broken_val: bool = _motor_controller != null and is_instance_valid(_motor_controller) and _motor_controller.motor_broken
	var uses_rem: int = _motor_controller.electric_uses_remaining if (_motor_controller != null and is_instance_valid(_motor_controller)) else 0
	var max_uses: int = _motor_controller.max_electric_uses if (_motor_controller != null and is_instance_valid(_motor_controller)) else 1
	var emerg_pull: bool = _motor_controller != null and is_instance_valid(_motor_controller) and _motor_controller.is_emergency_pulling
	var crank_act: bool = _crank_controller != null and is_instance_valid(_crank_controller) and _crank_controller.is_active()
	var crank_simple: bool = _crank_controller != null and is_instance_valid(_crank_controller) and _crank_controller.simplified_hold_mode
	return {
		"dredge_state": get_dredge_state_name(),
		"line_state": get_line_visual_state_name(),
		"attachment_mode": get_attachment_mode_name(),
		"haul_mode": int(haul_mode),
		"current_length": current_length,
		"max_length": max_length,
		"tension": _get_effective_tension(),
		"resistance": resistance_intensity,
		"line_speed": line_speed,
		"remaining_turns": _remaining_turns,
		"active_layers": _active_layers,
		"haul_stage": _haul_stage,
		"motor_broken": motor_broken_val,
		"electric_uses_remaining": uses_rem,
		"max_electric_uses": max_uses,
		"emergency_pulling": emerg_pull,
		"crank_active": crank_act,
		"simplified_crank": crank_simple,
		"ratchet_locked_length": _ratchet_locked_length,
		"hook_bound": _hook_mesh != null and is_instance_valid(_hook_mesh),
		"drum_bound": _drum_mesh != null and is_instance_valid(_drum_mesh),
	}


func get_stretch_ratio() -> float:
	return stretch_ratio


func get_tension_factor() -> float:
	return clampf((stretch_ratio - yellow_threshold) / maxf(1.0 - yellow_threshold, 0.001), 0.0, 1.0)


func get_rope_color() -> Color:
	return current_color


func get_remaining_rope_length() -> float:
	return _remaining_length


func get_remaining_turns() -> float:
	return _remaining_turns


func get_total_turns() -> float:
	return _total_turns


func get_active_layers() -> int:
	return _active_layers


func get_spool_rotation_radians() -> float:
	return _spool_rotation_radians


func is_spool_empty() -> bool:
	return _remaining_turns <= 0.001


func get_rope_points() -> PackedVector3Array:
	return _rope_points


func apply_elastic_constraint(
	player_position: Vector3,
	desired_velocity: Vector3,
	delta: float
) -> Dictionary:
	# Medida estável a partir do centro fixo do carretel (evita oscilação de realimentação).
	var anchor: Vector3 = get_anchor_global_position()
	var to_player: Vector3 = player_position - anchor
	var dist: float = to_player.length()

	current_length = dist
	stretch_ratio = clampf(dist / maxf(max_length, 0.1), 0.0, 1.0)
	current_color = evaluate_rope_color(stretch_ratio)

	if not is_linked or attachment_mode != AttachmentMode.PLAYER or dist <= 0.001:
		return {
			"velocity": desired_velocity,
			"clamped_position": player_position,
			"position_clamped": false,
		}

	var radial_dir: Vector3 = to_player / dist
	var out_speed: float = desired_velocity.dot(radial_dir)
	var result_vel: Vector3 = desired_velocity
	var clamped_position: Vector3 = player_position
	var position_clamped: bool = false

	if dist >= max_length:
		position_clamped = true
		clamped_position = anchor + radial_dir * max_length
		if out_speed > 0.0:
			result_vel -= radial_dir * out_speed
		result_vel -= radial_dir * minf((dist - max_length) * elastic_stiffness + 0.5, 4.0)
	elif stretch_ratio > yellow_threshold:
		var tension: float = get_tension_factor()
		if out_speed > 0.0:
			result_vel -= radial_dir * (out_speed * tension * 0.72)
		result_vel -= radial_dir * (tension * elastic_stiffness * 0.25 * maxf(delta * 60.0, 1.0) * 0.15)

	return {
		"velocity": result_vel,
		"clamped_position": clamped_position,
		"position_clamped": position_clamped,
	}


func step_rope_simulation(player_attach_world: Vector3, delta: float) -> void:
	# Nunca permite que chamadas externas do jogador roubem ou corrompam a simulação de um RescueTarget.
	if attachment_mode == AttachmentMode.HEAVY_TARGET:
		return
	_step_rope_simulation_internal(player_attach_world, delta)


func _step_rope_simulation_internal(target_attach_world: Vector3, delta: float) -> void:
	# Distância medida a partir do ponto de saída no carretel para eliminar realimentação na rotação.
	var anchor_world: Vector3 = get_anchor_global_position()
	var dist: float = anchor_world.distance_to(target_attach_world)
	if delta > 0.0001:
		var inst_speed: float = (dist - _prev_deployed_length) / delta
		line_speed = lerpf(line_speed, inst_speed, 1.0 - exp(-10.0 * delta))
	_prev_deployed_length = dist
	current_length = dist
	stretch_ratio = clampf(dist / maxf(max_length, 0.1), 0.0, 1.0)
	var linked_or_heavy: bool = is_linked or attachment_mode == AttachmentMode.HEAVY_TARGET
	if not is_winching_heavy_target and haul_mode != HaulMode.EMERGENCY_PLAYER:
		dredge_tension = stretch_ratio if linked_or_heavy else 0.0
		resistance_intensity = clampf((stretch_ratio - 0.72) / 0.28, 0.0, 1.0) if linked_or_heavy else 0.0
		if linked_or_heavy and dredge_state != DredgeState.COMPLETE:
			if stretch_ratio >= 0.88:
				_set_dredge_state(DredgeState.RESISTANCE)
			elif absf(line_speed) > 0.12:
				_set_dredge_state(DredgeState.PAYING_OUT if line_speed > 0.0 else DredgeState.HAULING)
			else:
				_set_dredge_state(DredgeState.IDLE)
			_update_line_visual_state()
	current_color = evaluate_rope_color(_get_effective_tension())

	_update_spool_state_and_mesh(dist, false)

	if not linked_or_heavy:
		return

	_rope_points = _build_guided_rope_points(anchor_world, target_attach_world)
	_redraw_deployed_rope()


func update_rope_visual(player_attach_position: Vector3) -> void:
	step_rope_simulation(player_attach_position, 1.0 / 60.0)


func _reset_rope_chain() -> void:
	_rope_points.resize(ROPE_NODE_COUNT)
	var anchor: Vector3 = get_anchor_global_position()
	for i: int in range(ROPE_NODE_COUNT):
		_rope_points[i] = anchor


func _build_guided_rope_points(anchor_world: Vector3, attach_world: Vector3) -> PackedVector3Array:
	var waypoints := PackedVector3Array()
	waypoints.append(anchor_world)

	var guide_locals: Array[Vector3] = _compute_boat_guide_points_local(attach_world)
	if _boat != null:
		for gp: Vector3 in guide_locals:
			waypoints.append(_boat.to_global(gp))

	var rope_approach_world: Vector3 = waypoints[waypoints.size() - 1]
	var eff_tension: float = _get_effective_tension()
	var rope_end_world: Vector3 = _update_deployed_hook(attach_world, rope_approach_world, eff_tension)

	# Evita dobra/sobreposição da corda atravessando o mosquetão quando o jogador está colado ao guincho.
	if guide_locals.is_empty():
		var span_to_hook: Vector3 = rope_end_world - anchor_world
		var span_to_attach: Vector3 = attach_world - anchor_world
		if span_to_hook.length() < 0.06 or span_to_hook.dot(span_to_attach) <= 0.0:
			return PackedVector3Array()

	waypoints.append(rope_end_world)

	var sampled: PackedVector3Array = _sample_polyline(waypoints, ROPE_NODE_COUNT)
	var total_span: float = anchor_world.distance_to(rope_end_world)
	var sag_max: float = clampf(total_span * 0.075, 0.06, 0.65) * pow(1.0 - eff_tension, 1.45)

	var boat_ref: Boat = _boat if _boat != null else _resolve_boat()
	var hull_aabb: AABB = boat_ref.get_hull_aabb_local() if boat_ref != null else AABB()
	var cabin_aabb: AABB = boat_ref.get_cabin_aabb_local() if boat_ref != null else AABB()
	var deck_y: float = boat_ref.get_deck_floor_y_local() if boat_ref != null else 0.0
	var aft_min_x: float = cabin_aabb.end.x - 0.15
	var aft_max_x: float = hull_aabb.end.x - 0.12
	var hull_center_z: float = hull_aabb.get_center().z
	var deck_half_z: float = maxf(hull_aabb.size.z * 0.5 - 0.07, 0.3)
	var deck_clamp_y: float = deck_y + 0.03

	var chord_dir: Vector3 = rope_end_world - anchor_world
	if chord_dir.length_squared() <= 0.0001:
		chord_dir = Vector3.DOWN
	else:
		chord_dir = chord_dir.normalized()
	var ref_up: Vector3 = Vector3.UP if absf(chord_dir.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var perp_a: Vector3 = chord_dir.cross(ref_up).normalized()
	var perp_b: Vector3 = chord_dir.cross(perp_a).normalized()

	var vib_active: bool = is_linked and eff_tension >= vibration_tension_threshold
	var vib_factor: float = 0.0
	if vib_active:
		vib_factor = clampf(
			(eff_tension - vibration_tension_threshold) / maxf(1.0 - vibration_tension_threshold, 0.05),
			0.0,
			1.0
		)
	var vib_amp: float = vibration_amplitude * vib_factor

	for i: int in range(1, ROPE_NODE_COUNT - 1):
		var t: float = float(i) / float(ROPE_NODE_COUNT - 1)
		var pt: Vector3 = sampled[i]
		var env: float = pow(sin(t * PI), 1.35)
		if guide_locals.is_empty():
			pt.y -= sag_max * env
		elif t > 0.45:
			var free_t: float = (t - 0.45) / 0.55
			pt.y -= sag_max * 0.85 * pow(sin(free_t * PI), 1.35)

		if vib_active and vib_amp > 0.0001:
			var w1: float = sin(_vibration_phase + t * 8.0)
			var w2: float = 0.45 * cos(_vibration_phase * 1.3 + t * 5.0)
			pt += (perp_a * w1 + perp_b * w2) * (vib_amp * env)

		if boat_ref != null:
			var lp: Vector3 = boat_ref.to_local(pt)
			if (
				lp.x >= aft_min_x
				and lp.x <= aft_max_x
				and absf(lp.z - hull_center_z) <= deck_half_z
				and lp.y >= deck_y - 0.25
				and lp.y < deck_clamp_y
			):
				lp.y = deck_clamp_y
				pt = boat_ref.to_global(lp)
		sampled[i] = pt

	sampled[0] = anchor_world
	sampled[ROPE_NODE_COUNT - 1] = rope_end_world
	return sampled


func _compute_boat_guide_points_local(attach_world: Vector3) -> Array[Vector3]:
	var guides: Array[Vector3] = []
	if _boat == null:
		_boat = _resolve_boat()
	if _boat == null:
		return guides

	var lp: Vector3 = _boat.to_local(attach_world)
	var hull_aabb: AABB = _boat.get_hull_aabb_local()
	var cabin_aabb: AABB = _boat.get_cabin_aabb_local()
	var deck_y: float = _boat.get_deck_floor_y_local()
	var reel_local: Vector3 = _boat.to_local(get_reel_center_global_position())

	var hull_center_z: float = hull_aabb.get_center().z
	var deck_half_z: float = maxf(hull_aabb.size.z * 0.5 - 0.07, 0.3)
	var aft_min_x: float = cabin_aabb.end.x - 0.15
	var aft_max_x: float = hull_aabb.end.x - 0.12
	var gunwale_y: float = hull_aabb.end.y
	var rail_y: float = maxf(gunwale_y + 0.02, deck_y + 0.26)
	var port_inner_z: float = hull_aabb.position.z + 0.05
	var port_edge_z: float = hull_aabb.position.z - 0.06
	var starboard_inner_z: float = hull_aabb.end.z - 0.06
	var stern_clear_x: float = hull_aabb.end.x + 0.05

	# 1. Sobre o convés traseiro aberto: ligação direta sem guias extras.
	if (
		lp.x >= aft_min_x
		and lp.x <= aft_max_x
		and absf(lp.z - hull_center_z) <= deck_half_z
		and lp.y >= deck_y - 0.10
	):
		return guides

	# 2. Lado do carretel (bombordo, -Z): guia simples na borda superior para não cortar o casco.
	if lp.z <= port_inner_z:
		if lp.y < gunwale_y:
			guides.append(Vector3(
				clampf(lp.x, cabin_aabb.position.x + 0.85, hull_aabb.end.x - 0.33),
				gunwale_y - 0.02,
				port_edge_z
			))
		return guides

	# 3. Lado oposto (estibordo / escada, +Z) ou popa: contorna pela popa ou pela proa.
	if lp.x >= cabin_aabb.get_center().x:
		guides.append(Vector3(stern_clear_x, rail_y, reel_local.z))
		if lp.z > starboard_inner_z and lp.y < gunwale_y:
			guides.append(Vector3(stern_clear_x, gunwale_y - 0.06, hull_aabb.end.z - 0.04))
		return guides

	# 4. À frente da cabine / proa: contorna externamente a lateral de bombordo e a proa.
	guides.append(Vector3(aft_min_x, rail_y, port_edge_z - 0.02))
	guides.append(Vector3(hull_aabb.position.x + 0.15, rail_y, hull_aabb.position.z + 0.02))
	if lp.z > hull_center_z - 0.12:
		guides.append(Vector3(hull_aabb.position.x - 0.09, rail_y, hull_center_z))
	return guides


func _sample_polyline(waypoints: PackedVector3Array, count: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(count)
	if waypoints.size() < 2:
		var fallback: Vector3 = waypoints[0] if waypoints.size() == 1 else Vector3.ZERO
		for i: int in range(count):
			out[i] = fallback
		return out

	var cum_len := PackedFloat32Array()
	cum_len.resize(waypoints.size())
	cum_len[0] = 0.0
	for i: int in range(1, waypoints.size()):
		cum_len[i] = cum_len[i - 1] + waypoints[i - 1].distance_to(waypoints[i])

	var total_len: float = cum_len[waypoints.size() - 1]
	if total_len <= 0.0001:
		for i: int in range(count):
			out[i] = waypoints[0]
		return out

	var seg_idx: int = 0
	for i: int in range(count):
		var target_d: float = (float(i) / float(count - 1)) * total_len
		while seg_idx < waypoints.size() - 2 and cum_len[seg_idx + 1] < target_d:
			seg_idx += 1
		var seg_start_d: float = cum_len[seg_idx]
		var seg_end_d: float = cum_len[seg_idx + 1]
		var seg_t: float = clampf(
			(target_d - seg_start_d) / maxf(seg_end_d - seg_start_d, 0.0001),
			0.0,
			1.0
		)
		out[i] = waypoints[seg_idx].lerp(waypoints[seg_idx + 1], seg_t)
	return out


func _update_spool_state_and_mesh(deployed_distance: float, force_rebuild: bool) -> void:
	if _layer_radii.is_empty():
		_build_spool_capacity()

	var clamped_world_dist: float = clampf(deployed_distance, 0.0, maxf(max_length, 0.001))
	var ratio: float = clamped_world_dist / maxf(max_length, 0.001)
	if ratio >= 0.995:
		ratio = 1.0
	var unwound_stored_len: float = ratio * _total_stored_length
	_remaining_length = maxf(_total_stored_length - unwound_stored_len, 0.0)

	var remaining_turns: float = 0.0
	var active_layers: int = 0
	var len_left: float = _remaining_length
	var top_layer_radius: float = base_layer_radius
	var exit_x: float = 0.0
	var half_span_x: float = float(maxi(turns_per_layer, 1) - 1) * turn_spacing * 0.5

	for layer_idx: int in range(_layer_radii.size()):
		if len_left <= 0.001:
			break
		var r: float = _layer_radii[layer_idx]
		var turn_len: float = _layer_turn_lengths[layer_idx]
		var turns_in_layer: float = _layer_turns[layer_idx]
		var layer_max_len: float = turn_len * turns_in_layer
		var layer_used_len: float = minf(len_left, layer_max_len)
		var layer_turns_used: float = layer_used_len / maxf(turn_len, 0.001)

		remaining_turns += layer_turns_used
		active_layers = layer_idx + 1
		top_layer_radius = r
		len_left -= layer_used_len

		var dir_sign: float = 1.0 if (layer_idx % 2) == 0 else -1.0
		var start_x: float = -half_span_x if dir_sign > 0.0 else half_span_x
		exit_x = clampf(start_x + dir_sign * layer_turns_used * turn_spacing, -half_span_x, half_span_x)

	_remaining_turns = remaining_turns
	_active_layers = active_layers
	var unwound_turns: float = maxf(_total_turns - _remaining_turns, 0.0)
	_spool_rotation_radians = unwound_turns * TAU

	# Orientação aplicada em sincronia no `coil_pivot` E no tambor 3D `carretel_corda` (eixo local X).
	var drum_rot_basis := Basis(Vector3.RIGHT, _spool_rotation_radians)
	if coil_pivot != null:
		coil_pivot.transform = Transform3D(drum_rot_basis, Vector3.ZERO)
	_ensure_visual_parts_cached()
	if _drum_mesh != null and is_instance_valid(_drum_mesh):
		_drum_mesh.transform = _drum_rest_transform * Transform3D(drum_rot_basis, Vector3.ZERO)

	if is_spool_empty():
		_spool_exit_local = Vector3(0.0, 0.0, -(base_layer_radius + rope_radius))
	else:
		_spool_exit_local = Vector3(exit_x, 0.0, -(top_layer_radius + rope_radius))

	if anchor_point != null:
		anchor_point.position = _spool_exit_local

	var eff_tension: float = _get_effective_tension()
	if _spool_material != null:
		_spool_material.albedo_color = base_rope_color.lerp(current_color, clampf(maxf(ratio, eff_tension), 0.0, 1.0))

	if force_rebuild or absf(_remaining_turns - _last_built_turns) >= COIL_REBUILD_EPSILON_TURNS:
		_last_built_turns = _remaining_turns
		_rebuild_spool_mesh(_remaining_length)

	if _crank_controller != null and is_instance_valid(_crank_controller):
		_crank_controller.sync_visual_from_spool(_spool_rotation_radians)


func _step_heavy_haul(delta: float, speed_override: float = -1.0) -> void:
	if attached_heavy_target == null or not is_instance_valid(attached_heavy_target):
		return
	if _boat == null:
		_boat = _resolve_boat()

	_haul_elapsed += delta
	var attach_world: Vector3 = attached_heavy_target.get_tether_attach_global_position()
	var attach_offset: Vector3 = attach_world - attached_heavy_target.global_position
	var pull_goal: Vector3 = get_heavy_winch_pull_target_global_position()
	var stage_goal: Vector3 = _compute_safe_haul_goal_world(attach_world, pull_goal)
	var base_speed: float = speed_override if speed_override > 0.0 else heavy_winch_speed

	# Resistência procedural: sucção de descolamento do fundo + arrasto submerso + leve pulso orgânico.
	var height_off_start: float = maxf(attached_heavy_target.global_position.y - _haul_start_y, 0.0)
	var breakaway_t: float = 1.0 - smoothstep(0.0, maxf(seabed_breakaway_height, 0.2), height_off_start)
	var submerged: bool = false
	if _boat != null and _boat.ocean != null:
		submerged = attach_world.y < _boat.ocean.get_wave_height(attach_world) - 0.05
	var drag_base: float = 0.38 if submerged else 0.14
	var pulse: float = 0.08 * sin(_haul_elapsed * 2.7)
	resistance_intensity = clampf(
		maxf(breakaway_t * seabed_breakaway_resistance, drag_base) + pulse,
		0.0,
		1.0
	)

	var speed_scale: float = 1.0 - clampf(resistance_intensity * resistance_factor, 0.0, 0.72)
	var target_speed: float = base_speed * speed_scale
	var to_goal: Vector3 = stage_goal - attach_world
	var dist_to_goal: float = to_goal.length()
	var desired_vel: Vector3 = Vector3.ZERO
	if dist_to_goal > 0.005:
		var ramp_down: float = clampf(dist_to_goal / 1.15, 0.22, 1.0)
		desired_vel = (to_goal / dist_to_goal) * (target_speed * ramp_down)

	var damp_alpha: float = 1.0 - exp(-maxf(load_damping, 0.5) * delta)
	var accel_step: float = maxf(hauling_acceleration, 0.5) * delta
	var blended_vel: Vector3 = _haul_velocity.lerp(desired_vel, damp_alpha)
	_haul_velocity = _haul_velocity.move_toward(blended_vel, accel_step + 0.5 * damp_alpha)
	if _haul_velocity.length() > base_speed:
		_haul_velocity = _haul_velocity.normalized() * base_speed

	var next_origin: Vector3 = attached_heavy_target.global_position + _haul_velocity * delta
	if _boat != null:
		next_origin = _enforce_hull_and_cabin_clearance(next_origin, attach_offset)
	attached_heavy_target.global_position = next_origin

	# Suave balanço alinhado ao movimento durante içamento, nivelando ao chegar no convés.
	var current_basis: Basis = attached_heavy_target.global_transform.basis.orthonormalized()
	var target_basis: Basis = Basis.IDENTITY
	if _haul_stage == 0 and _haul_velocity.length_squared() > 0.04:
		var sway_ang: float = clampf(_haul_velocity.length() * 0.05, 0.0, 0.16)
		target_basis = Basis(Vector3.RIGHT, sin(_haul_elapsed * 2.1) * sway_ang) * Basis(Vector3.FORWARD, cos(_haul_elapsed * 1.6) * sway_ang * 0.7)
	attached_heavy_target.global_transform.basis = current_basis.slerp(target_basis, minf(delta * 3.8, 1.0))

	# Tensão e estado unificados alimentam tambor, cabo, gancho, HUD e reação segura do barco.
	var speed_load: float = clampf(_haul_velocity.length() / maxf(base_speed, 0.1), 0.0, 1.0)
	dredge_tension = clampf(
		lerpf(0.42, max_pull_tension, resistance_intensity * 0.85 + speed_load * 0.20),
		0.0,
		max_pull_tension
	)
	_set_dredge_state(DredgeState.RESISTANCE if resistance_intensity >= 0.58 else DredgeState.HAULING)
	_update_line_visual_state()
	_apply_boat_load_reaction(attached_heavy_target.get_tether_attach_global_position())

	var new_attach: Vector3 = attached_heavy_target.get_tether_attach_global_position()
	if _check_heavy_target_snap_pre_clamp():
		return
	_step_rope_simulation_internal(new_attach, delta)

	if _haul_stage == 1 and new_attach.distance_to(pull_goal) <= heavy_winch_arrival_distance:
		_complete_heavy_winch_rescue()


func _compute_safe_haul_goal_world(attach_world: Vector3, pull_goal: Vector3) -> Vector3:
	if _boat == null:
		_haul_stage = 1
		return pull_goal

	var hull_aabb: AABB = _boat.get_hull_aabb_local()
	var cabin_aabb: AABB = _boat.get_cabin_aabb_local()
	var deck_y: float = _boat.get_deck_floor_y_local()
	var gunwale_y: float = hull_aabb.end.y
	var reel_local: Vector3 = _boat.to_local(get_reel_center_global_position())
	var attach_local: Vector3 = _boat.to_local(attach_world)

	var lane_x: float = clampf(reel_local.x, cabin_aabb.end.x + 0.55, hull_aabb.end.x - 0.25)
	var lane_z: float = hull_aabb.position.z - maxf(haul_hull_clearance, 0.45)
	var lane_y: float = maxf(gunwale_y + maxf(haul_gunwale_lift_margin, 0.25), deck_y + 0.55)
	var outboard_goal_local := Vector3(lane_x, lane_y, lane_z)

	if _haul_stage == 0:
		var horiz_dist: float = Vector2(attach_local.x - lane_x, attach_local.z - lane_z).length()
		if attach_local.y >= gunwale_y + 0.12 and (horiz_dist <= 0.90 or attach_local.z <= hull_aabb.position.z - 0.15 or attach_local.distance_to(reel_local) <= 1.25):
			_haul_stage = 1
		else:
			return _boat.to_global(outboard_goal_local)

	return pull_goal


func _enforce_hull_and_cabin_clearance(origin_world: Vector3, attach_offset: Vector3) -> Vector3:
	if _boat == null:
		return origin_world
	var local_origin: Vector3 = _boat.to_local(origin_world)
	var cargo_radius: float = 0.36
	var hull_aabb: AABB = _boat.get_hull_aabb_local()
	var cabin_aabb: AABB = _boat.get_cabin_aabb_local()
	var gunwale_y: float = hull_aabb.end.y

	# Nunca atravessa a cabine impermeável (`CabinCollision`).
	var cab_pad: AABB = cabin_aabb.grow(cargo_radius + 0.08)
	if cab_pad.has_point(local_origin):
		var d_aft: float = absf(cab_pad.end.x - local_origin.x)
		var d_port: float = absf(local_origin.z - cab_pad.position.z)
		if d_port <= d_aft:
			local_origin.z = cab_pad.position.z - 0.02
		else:
			local_origin.x = cab_pad.end.x + 0.02

	# Enquanto abaixo da borda do costado (Stage 0), mantém carga fora do casco em V e dos tubos.
	if _haul_stage == 0 and local_origin.y < gunwale_y + 0.15:
		var hull_pad: AABB = hull_aabb.grow(cargo_radius)
		if hull_pad.has_point(local_origin):
			var dist_port_side: float = absf(local_origin.z - hull_pad.position.z)
			var dist_stern_side: float = absf(hull_pad.end.x - local_origin.x)
			var dist_below: float = absf(local_origin.y - hull_pad.position.y)
			if dist_port_side <= dist_stern_side and dist_port_side <= dist_below:
				local_origin.z = hull_pad.position.z - 0.02
			elif dist_stern_side <= dist_below:
				local_origin.x = hull_pad.end.x + 0.02
			else:
				local_origin.y = hull_pad.position.y - 0.02

	# Também impede o ponto de engate de atravessar o fundo do casco.
	var local_attach: Vector3 = local_origin + _boat.global_transform.basis.inverse() * attach_offset
	if _haul_stage == 0 and local_attach.y < hull_aabb.position.y + 0.05 and local_attach.z > hull_aabb.position.z and local_attach.z < hull_aabb.end.z:
		local_origin.z = minf(local_origin.z, hull_aabb.position.z - cargo_radius)

	return _boat.to_global(local_origin)


func _apply_boat_load_reaction(target_attach_world: Vector3) -> void:
	if _boat == null or not _boat.has_method(&"set_dredge_load_reaction"):
		return
	var load_norm: float = clampf(_get_effective_tension(), 0.0, 1.0)
	if load_norm <= 0.01:
		_clear_boat_load_reaction()
		return
	var local_pull: Vector3 = _boat.to_local(target_attach_world)
	var hull_center: Vector3 = _boat.get_hull_aabb_local().get_center()
	var lever_z: float = clampf((local_pull.z - hull_center.z) / 2.2, -1.0, 1.0)
	var lever_x: float = clampf((local_pull.x - hull_center.x) / 3.5, -1.0, 1.0)

	# Adorna levemente para o lado da carga (bombordo -Z gera +rot_x em Godot), mantendo limites seguros.
	var roll_rad: float = -lever_z * deg_to_rad(boat_reaction_max_roll_deg) * load_norm
	var pitch_rad: float = lever_x * deg_to_rad(boat_reaction_max_pitch_deg) * load_norm
	var heave_offset: float = -boat_reaction_max_heave * load_norm
	var yaw_rate: float = -lever_z * boat_reaction_max_yaw_rate * load_norm
	_boat.set_dredge_load_reaction(roll_rad, pitch_rad, heave_offset, yaw_rate)


func _clear_boat_load_reaction() -> void:
	if _boat != null and _boat.has_method(&"clear_dredge_load_reaction"):
		_boat.clear_dredge_load_reaction()


func _ensure_visual_parts_cached() -> void:
	if _boat == null:
		_boat = _resolve_boat()
	if _boat == null:
		return
	if _visual_cache_resolved and is_instance_valid(_drum_mesh) and is_instance_valid(_hook_mesh):
		return
	if _drum_mesh == null or not is_instance_valid(_drum_mesh):
		_drum_mesh = _boat.find_visual_part("carretel_corda")
		if _drum_mesh != null:
			_drum_rest_transform = _drum_mesh.transform
	if _hook_mesh == null or not is_instance_valid(_hook_mesh):
		_hook_mesh = _boat.find_visual_part("gancho_reboque")
		if _hook_mesh != null:
			_hook_rest_transform = _hook_mesh.transform
	_visual_cache_resolved = (_drum_mesh != null and _hook_mesh != null)


func _update_deployed_hook(attach_world: Vector3, rope_approach_world: Vector3, eff_tension: float) -> Vector3:
	_ensure_visual_parts_cached()
	if _hook_mesh == null or not is_instance_valid(_hook_mesh) or not _hook_mesh.is_inside_tree():
		return attach_world

	var to_rope_dir: Vector3 = rope_approach_world - attach_world
	if to_rope_dir.length_squared() <= 0.0001:
		to_rope_dir = Vector3.UP
	else:
		to_rope_dir = to_rope_dir.normalized()

	var ref_axis: Vector3 = Vector3.FORWARD if absf(to_rope_dir.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var hook_x: Vector3 = to_rope_dir.cross(ref_axis).normalized()
	var hook_z: Vector3 = hook_x.cross(to_rope_dir).normalized()
	var hook_basis := Basis(hook_x, to_rope_dir, hook_z).orthonormalized()

	if eff_tension >= vibration_tension_threshold:
		var vib_ratio: float = clampf(
			(eff_tension - vibration_tension_threshold) / maxf(1.0 - vibration_tension_threshold, 0.05),
			0.0,
			1.0
		)
		var jitter_ang: float = sin(_vibration_phase * 1.15) * deg_to_rad(1.6) * vib_ratio
		hook_basis = hook_basis * Basis(Vector3.UP, jitter_ang)

	var hook_scale: Vector3 = _get_hook_world_scale()
	var scaled_basis: Basis = hook_basis.scaled(hook_scale)

	if attachment_mode == AttachmentMode.HEAVY_TARGET:
		_hook_mesh.visible = true
		var target_origin: Vector3 = attach_world - hook_basis * hook_clip_local_offset
		_hook_mesh.global_transform = Transform3D(scaled_basis, target_origin)
		return target_origin + hook_basis * hook_rope_eye_local_offset

	if attachment_mode == AttachmentMode.PLAYER:
		var lead_dist: float = minf(player_hook_lead_offset, maxf(current_length * 0.35, 0.0))
		var clip_world: Vector3 = attach_world + to_rope_dir * lead_dist
		var player_origin: Vector3 = clip_world - hook_basis * hook_clip_local_offset
		_hook_mesh.global_transform = Transform3D(scaled_basis, player_origin)

		var show_hook: bool = false
		var vp: Viewport = get_viewport() if is_inside_tree() else null
		var cam: Camera3D = vp.get_camera_3d() if vp != null else null
		if cam != null and current_length > 0.35:
			var cam_fwd: Vector3 = -cam.global_transform.basis.z
			var dot_rope: float = cam_fwd.dot(to_rope_dir)
			var anchor_world: Vector3 = get_anchor_global_position()
			var to_boat: Vector3 = anchor_world - cam.global_position
			var dot_boat: float = cam_fwd.dot(to_boat.normalized()) if to_boat.length_squared() > 0.0001 else dot_rope
			show_hook = maxf(dot_rope, dot_boat) >= player_hook_view_dot_threshold

		_hook_mesh.visible = show_hook
		# Termina sempre na argola superior do mosquetão (nunca estende até o torso do jogador).
		return player_origin + hook_basis * hook_rope_eye_local_offset

	_restore_hook_pose()
	return attach_world


func _get_hook_world_scale() -> Vector3:
	var rest_scale: Vector3 = _hook_rest_transform.basis.get_scale()
	if _hook_mesh != null and is_instance_valid(_hook_mesh):
		var parent_node: Node3D = _hook_mesh.get_parent() as Node3D
		if parent_node != null and parent_node.is_inside_tree():
			return parent_node.global_transform.basis.get_scale() * rest_scale
	return rest_scale


func _restore_hook_pose() -> void:
	_ensure_visual_parts_cached()
	if _hook_mesh == null or not is_instance_valid(_hook_mesh):
		return
	_hook_mesh.visible = true
	_hook_mesh.transform = _hook_rest_transform


func _get_effective_tension() -> float:
	if not is_linked:
		return 0.0
	return clampf(maxf(stretch_ratio, dredge_tension), 0.0, 1.0)


func _set_dredge_state(new_state: DredgeState) -> void:
	if dredge_state == new_state:
		return
	var old_state: DredgeState = dredge_state
	dredge_state = new_state
	dredge_state_changed.emit(new_state, old_state)


func _update_line_visual_state() -> void:
	if not is_linked and attachment_mode != AttachmentMode.HEAVY_TARGET:
		line_visual_state = LineVisualState.SLACK
		return
	if is_winching_heavy_target:
		line_visual_state = LineVisualState.LOCKED if resistance_intensity >= 0.72 else LineVisualState.HAULING
		return
	var eff: float = _get_effective_tension()
	if eff >= 0.88:
		line_visual_state = LineVisualState.LOCKED
	elif eff >= yellow_threshold:
		line_visual_state = LineVisualState.TAUT
	elif line_speed < -0.15:
		line_visual_state = LineVisualState.HAULING
	else:
		line_visual_state = LineVisualState.SLACK


func _reset_dredge_runtime_state(completed: bool) -> void:
	current_length = 0.0
	stretch_ratio = 0.0
	dredge_tension = 0.0
	line_speed = 0.0
	resistance_intensity = 0.0
	_prev_deployed_length = 0.0
	_haul_velocity = Vector3.ZERO
	_haul_elapsed = 0.0
	_haul_stage = 0
	_vibration_phase = 0.0
	current_color = base_rope_color
	line_visual_state = LineVisualState.SLACK
	if completed:
		_complete_timer = maxf(complete_state_hold_seconds, 0.25)
		_set_dredge_state(DredgeState.COMPLETE)
	else:
		_complete_timer = 0.0
		_set_dredge_state(DredgeState.IDLE)
	_clear_boat_load_reaction()
	if _drum_mesh != null and is_instance_valid(_drum_mesh):
		_drum_mesh.transform = _drum_rest_transform
	if _hook_mesh != null and is_instance_valid(_hook_mesh):
		_hook_mesh.visible = true
		_hook_mesh.transform = _hook_rest_transform


func _rebuild_spool_mesh(remaining_len: float) -> void:
	if spool_coil == null or _spool_immediate_mesh == null:
		return
	_spool_immediate_mesh.clear_surfaces()
	if remaining_len <= 0.001 or is_spool_empty():
		spool_coil.visible = false
		return

	var coil_points := PackedVector3Array()
	var len_left: float = remaining_len
	var half_span_x: float = float(maxi(turns_per_layer, 1) - 1) * turn_spacing * 0.5

	for layer_idx: int in range(_layer_radii.size()):
		if len_left <= 0.001:
			break
		var r: float = _layer_radii[layer_idx]
		var turn_len: float = _layer_turn_lengths[layer_idx]
		var turns_in_layer: float = _layer_turns[layer_idx]
		var layer_max_len: float = turn_len * turns_in_layer
		var layer_used_len: float = minf(len_left, layer_max_len)
		var layer_turns_used: float = layer_used_len / maxf(turn_len, 0.001)
		len_left -= layer_used_len

		var dir_sign: float = 1.0 if (layer_idx % 2) == 0 else -1.0
		var start_x: float = -half_span_x if dir_sign > 0.0 else half_span_x
		var steps: int = maxi(int(ceil(layer_turns_used * float(COIL_STEPS_PER_TURN))), 1)

		for s: int in range(steps + 1):
			var frac_turns: float = minf(float(s) / float(COIL_STEPS_PER_TURN), layer_turns_used)
			var theta: float = frac_turns * TAU
			var x_pos: float = clampf(start_x + dir_sign * frac_turns * turn_spacing, -half_span_x, half_span_x)
			coil_points.append(Vector3(x_pos, sin(theta) * r, -cos(theta) * r))

	if coil_points.size() < 2:
		spool_coil.visible = false
		return

	spool_coil.visible = true
	_build_tube_surface(_spool_immediate_mesh, coil_points, rope_radius * 0.92)


func _redraw_deployed_rope() -> void:
	if _rope_immediate_mesh == null or rope_mesh == null:
		return
	_rope_immediate_mesh.clear_surfaces()
	if (not is_linked and attachment_mode != AttachmentMode.HEAVY_TARGET) or _rope_points.size() < 2:
		rope_mesh.visible = false
		return

	var total_span: float = _rope_points[0].distance_to(_rope_points[_rope_points.size() - 1])
	if total_span <= 0.005:
		rope_mesh.visible = false
		return

	if _rope_material != null:
		_rope_material.albedo_color = current_color

	rope_mesh.global_transform = Transform3D.IDENTITY
	rope_mesh.visible = true
	_build_tube_surface(_rope_immediate_mesh, _rope_points, rope_radius)


func _build_tube_surface(target_mesh: ImmediateMesh, points: PackedVector3Array, radius: float) -> void:
	var count: int = points.size()
	if count < 2:
		return

	var ring_vertices := PackedVector3Array()
	ring_vertices.resize(count * ROPE_SIDES)
	var prev_side_a: Vector3 = Vector3.ZERO

	for i: int in range(count):
		var dir: Vector3
		if i == 0:
			dir = points[1] - points[0]
		elif i == count - 1:
			dir = points[count - 1] - points[count - 2]
		else:
			dir = points[i + 1] - points[i - 1]

		if dir.length_squared() <= 0.000001:
			dir = Vector3.FORWARD
		else:
			dir = dir.normalized()

		var side_a: Vector3
		if i == 0 or prev_side_a.length_squared() <= 0.000001:
			var ref_up: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
			side_a = dir.cross(ref_up).normalized()
		else:
			side_a = prev_side_a - dir * prev_side_a.dot(dir)
			if side_a.length_squared() <= 0.000001:
				var fallback_up: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
				side_a = dir.cross(fallback_up)
			side_a = side_a.normalized()

		var side_b: Vector3 = dir.cross(side_a).normalized()
		prev_side_a = side_a

		var base_idx: int = i * ROPE_SIDES
		for k: int in range(ROPE_SIDES):
			var angle: float = (float(k) + 0.5) * (TAU / float(ROPE_SIDES))
			var offset: Vector3 = (side_a * cos(angle) + side_b * sin(angle)) * radius
			ring_vertices[base_idx + k] = points[i] + offset

	target_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(count - 1):
		var ring_a_idx: int = i * ROPE_SIDES
		var ring_b_idx: int = (i + 1) * ROPE_SIDES
		for k: int in range(ROPE_SIDES):
			var k_next: int = (k + 1) % ROPE_SIDES
			var v00: Vector3 = ring_vertices[ring_a_idx + k]
			var v01: Vector3 = ring_vertices[ring_a_idx + k_next]
			var v10: Vector3 = ring_vertices[ring_b_idx + k]
			var v11: Vector3 = ring_vertices[ring_b_idx + k_next]

			target_mesh.surface_add_vertex(v00)
			target_mesh.surface_add_vertex(v10)
			target_mesh.surface_add_vertex(v11)

			target_mesh.surface_add_vertex(v00)
			target_mesh.surface_add_vertex(v11)
			target_mesh.surface_add_vertex(v01)
	target_mesh.surface_end()
