class_name BoatMotionAnimator
extends Node
## Controlador leve das animações visuais do barco (3 níveis de hélice + movimento sutil do casco).
## Anima exclusivamente nós visuais filhos (HelicePivot e BoatVisualPivot), sem tocar no nó raiz Boat.

enum PropSpeedTier {
	IDLE = 0,
	SLOW = 1,
	NORMAL = 2,
	FAST = 3,
}

const ANIM_PROP_SLOW: StringName = &"Anim_Prop_Slow"
const ANIM_PROP_NORMAL: StringName = &"Anim_Prop_Normal"
const ANIM_PROP_FAST: StringName = &"Anim_Prop_Fast"

const ANIM_MOVE_IDLE: StringName = &"Anim_Boat_Move_Idle"
const ANIM_MOVE_SLOW: StringName = &"Anim_Boat_Move_Slow"
const ANIM_MOVE_NORMAL: StringName = &"Anim_Boat_Move_Normal"
const ANIM_MOVE_FAST: StringName = &"Anim_Boat_Move_Fast"

const PIVOT_REST_POS: Vector3 = Vector3(0.0, 0.5, 0.0)
const PROP_PIVOT_NODE_NAME: String = "HelicePivot"
const REVERSE_SPEED_THRESHOLD_MPS: float = -0.1

@export_group("Speed Thresholds (km/h)")
@export var prop_speed_idle: float = 0.8
@export var prop_speed_slow: float = 1.2
@export var prop_speed_normal: float = 14.0
@export var prop_speed_fast: float = 29.0
@export var speed_hysteresis_kmh: float = 1.8

@export_group("Blending & Response")
@export var prop_blend_time: float = 0.25
@export var boat_move_blend_time: float = 0.30
@export var prop_decel_smoothing: float = 4.5

@export_group("Throttle Lever (Manete)")
@export var throttle_mesh_name: String = "manete"
@export var throttle_max_angle_degrees: float = 90.0
@export var throttle_rotation_axis: Vector3 = Vector3.BACK
@export var throttle_direction_sign: float = -1.0
@export var throttle_smoothing: float = 6.0
@export var allow_reverse_tilt: bool = false

@export_group("Compass Needle (Bússola 3D)")
@export var compass_needle_mesh_name: String = "Modulo_Compass_Needle"
@export var compass_north_offset_deg: float = 0.0
@export var compass_invert_direction: bool = false
@export var compass_smoothing: float = 8.0

@onready var _move_anim_player: AnimationPlayer = get_node_or_null(NodePath("BoatMoveAnimationPlayer")) as AnimationPlayer

var _boat: Boat = null
var _visual_root: Node3D = null
var _visual_pivot: Node3D = null
var _prop_anim_player: AnimationPlayer = null

var _current_tier: PropSpeedTier = PropSpeedTier.IDLE
var _current_prop_anim: StringName = &""
var _current_move_anim: StringName = &""
var _prop_speed_scale: float = 0.0
var _prop_paused: bool = true
var _is_reversing: bool = false

var _throttle_mesh: MeshInstance3D = null
var _throttle_rest_basis: Basis = Basis.IDENTITY
var _throttle_current_angle_rad: float = 0.0

var _compass_needle_mesh: MeshInstance3D = null
var _compass_needle_rest_basis: Basis = Basis.IDENTITY
var _compass_current_angle_rad: float = 0.0
var _compass_initialized: bool = false


func _ready() -> void:
	_boat = get_parent() as Boat
	if _boat != null:
		_visual_root = _boat.get_node_or_null(NodePath("VisualRoot")) as Node3D
		_visual_pivot = _boat.get_node_or_null(NodePath("VisualRoot/BoatVisualPivot")) as Node3D
	_ensure_move_animations()
	rebind_visual_rig()
	_apply_idle_state_immediate()


func _process(delta: float) -> void:
	if _boat == null:
		return

	var signed_speed_mps: float = _boat.current_forward_speed
	var speed_kmh: float = absf(signed_speed_mps) * Boat.MPS_TO_KMH
	var reversing: bool = signed_speed_mps < REVERSE_SPEED_THRESHOLD_MPS
	_is_reversing = reversing

	var next_tier: PropSpeedTier = _resolve_tier_with_hysteresis(speed_kmh, reversing)
	_current_tier = next_tier

	_update_propeller_animation(next_tier, speed_kmh, reversing, delta)
	_update_boat_move_animation(next_tier, reversing)
	_update_throttle_lever(signed_speed_mps, delta)
	_update_compass_needle(delta)

	if _boat.has_method(&"sync_visual_attachments_to_pivot"):
		_boat.sync_visual_attachments_to_pivot()


func rebind_visual_rig() -> void:
	if _boat != null:
		_visual_root = _boat.get_node_or_null(NodePath("VisualRoot")) as Node3D
		_visual_pivot = _boat.get_node_or_null(NodePath("VisualRoot/BoatVisualPivot")) as Node3D
	_prop_anim_player = _find_prop_animation_player()
	if _prop_anim_player != null:
		_prepare_prop_animation_library(_prop_anim_player)
	else:
		_ensure_fallback_prop_animation_player()

	_current_prop_anim = &""
	_prop_paused = true
	_prop_speed_scale = 0.0

	_bind_throttle_mesh(true)
	_bind_compass_needle_mesh(true)


func _resolve_visual_mesh(part_name: String) -> MeshInstance3D:
	if part_name.is_empty():
		return null
	if _boat != null:
		var exact: MeshInstance3D = _boat.find_visual_part(part_name, false)
		if exact != null and is_instance_valid(exact):
			return exact
		var sub: MeshInstance3D = _boat.find_visual_part(part_name, true)
		if sub != null and is_instance_valid(sub):
			return sub
	# Fallback direto em VisualRoot caso Boat._ready() ainda não tenha populado _model_parts_cache.
	var search_root: Node = _visual_root
	if search_root == null and _boat != null:
		search_root = _boat.get_node_or_null(NodePath("VisualRoot"))
	if search_root == null:
		return null
	var target_lower: String = part_name.strip_edges().to_lower()
	var sub_hit: MeshInstance3D = null
	var stack: Array[Node] = [search_root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var n_lower: String = node.name.to_lower()
			if n_lower == target_lower:
				return node as MeshInstance3D
			if sub_hit == null and n_lower.contains(target_lower):
				sub_hit = node as MeshInstance3D
		for child: Node in node.get_children():
			stack.append(child)
	return sub_hit


func _bind_throttle_mesh(reset_angle: bool = false) -> void:
	var prev: MeshInstance3D = _throttle_mesh
	var found: MeshInstance3D = _resolve_visual_mesh(throttle_mesh_name)
	if found != null:
		if found != prev or _throttle_rest_basis == Basis.IDENTITY:
			_throttle_mesh = found
			_throttle_rest_basis = found.transform.basis
		if reset_angle:
			_throttle_current_angle_rad = 0.0
	else:
		_throttle_mesh = null
		if reset_angle:
			_throttle_current_angle_rad = 0.0


func _bind_compass_needle_mesh(reset_init: bool = false) -> void:
	var prev: MeshInstance3D = _compass_needle_mesh
	var found: MeshInstance3D = _resolve_visual_mesh(compass_needle_mesh_name)
	if found != null:
		if found != prev or _compass_needle_rest_basis == Basis.IDENTITY:
			_compass_needle_mesh = found
			_compass_needle_rest_basis = found.transform.basis
		if reset_init:
			_compass_initialized = false
	else:
		_compass_needle_mesh = null
		if reset_init:
			_compass_initialized = false


func _update_throttle_lever(signed_speed_mps: float, delta: float) -> void:
	if _throttle_mesh == null or not is_instance_valid(_throttle_mesh):
		_bind_throttle_mesh(false)
		if _throttle_mesh == null:
			return
	var max_spd: float = maxf(_boat.max_forward_speed, 0.01)
	var min_norm: float = -1.0 if allow_reverse_tilt else 0.0
	var norm: float = clampf(signed_speed_mps / max_spd, min_norm, 1.0)
	var target_rad: float = deg_to_rad(throttle_max_angle_degrees) * norm * throttle_direction_sign
	var alpha: float = clampf(throttle_smoothing * delta, 0.0, 1.0)
	_throttle_current_angle_rad = lerpf(_throttle_current_angle_rad, target_rad, alpha)
	var axis: Vector3 = throttle_rotation_axis.normalized() if throttle_rotation_axis.length_squared() > 0.0001 else Vector3.BACK
	_throttle_mesh.transform.basis = _throttle_rest_basis * Basis(axis, _throttle_current_angle_rad)


func _update_compass_needle(delta: float) -> void:
	if _compass_needle_mesh == null or not is_instance_valid(_compass_needle_mesh):
		_bind_compass_needle_mesh(false)
		if _compass_needle_mesh == null:
			return
	# Mesma convenção do radar (radar_screen_canvas.gd): Norte global = -Z, proa = -basis.x.
	var fwd3: Vector3 = -_boat.global_transform.basis.x
	var fwd_xz := Vector2(fwd3.x, fwd3.z)
	if fwd_xz.length_squared() <= 0.0001:
		return
	fwd_xz = fwd_xz.normalized()
	var heading_rad: float = atan2(fwd_xz.x, -fwd_xz.y)
	# Mostra o rumo atual diretamente no mostrador fixo (N topo, E direita, S base, W esquerda).
	var dir_sign: float = 1.0 if compass_invert_direction else -1.0
	var target_rad: float = dir_sign * heading_rad + deg_to_rad(compass_north_offset_deg)
	if not _compass_initialized:
		_compass_current_angle_rad = target_rad
		_compass_initialized = true
	else:
		var alpha: float = clampf(compass_smoothing * delta, 0.0, 1.0)
		_compass_current_angle_rad = lerp_angle(_compass_current_angle_rad, target_rad, alpha)
	_compass_needle_mesh.transform.basis = _compass_needle_rest_basis * Basis(Vector3.BACK, _compass_current_angle_rad)


func _apply_idle_state_immediate() -> void:
	_current_tier = PropSpeedTier.IDLE
	_prop_speed_scale = 0.0
	_prop_paused = true
	if _prop_anim_player != null:
		_prop_anim_player.speed_scale = 0.0
		if _prop_anim_player.has_animation(ANIM_PROP_SLOW):
			_prop_anim_player.play(ANIM_PROP_SLOW, 0.0)
			_prop_anim_player.pause()
			_current_prop_anim = ANIM_PROP_SLOW
	if _move_anim_player != null and _move_anim_player.has_animation(ANIM_MOVE_IDLE):
		_move_anim_player.play(ANIM_MOVE_IDLE, 0.0)
		_current_move_anim = ANIM_MOVE_IDLE


func _resolve_tier_with_hysteresis(abs_speed_kmh: float, reversing: bool) -> PropSpeedTier:
	var h: float = maxf(speed_hysteresis_kmh, 0.0)
	var half_h: float = h * 0.5
	var idle_enter: float = maxf(prop_speed_idle, 0.0)
	var slow_enter: float = maxf(prop_speed_slow, idle_enter)
	var normal_enter: float = maxf(prop_speed_normal, slow_enter)
	var fast_enter: float = maxf(prop_speed_fast, normal_enter)

	if reversing:
		if _current_tier == PropSpeedTier.IDLE:
			return PropSpeedTier.SLOW if abs_speed_kmh >= slow_enter else PropSpeedTier.IDLE
		if abs_speed_kmh < maxf(idle_enter - half_h * 0.5, 0.2):
			return PropSpeedTier.IDLE
		if abs_speed_kmh >= normal_enter + half_h:
			return PropSpeedTier.NORMAL
		return PropSpeedTier.SLOW

	match _current_tier:
		PropSpeedTier.IDLE:
			if abs_speed_kmh >= fast_enter:
				return PropSpeedTier.FAST
			if abs_speed_kmh >= normal_enter:
				return PropSpeedTier.NORMAL
			if abs_speed_kmh >= slow_enter:
				return PropSpeedTier.SLOW
			return PropSpeedTier.IDLE
		PropSpeedTier.SLOW:
			if abs_speed_kmh >= fast_enter + half_h:
				return PropSpeedTier.FAST
			if abs_speed_kmh >= normal_enter + half_h:
				return PropSpeedTier.NORMAL
			if abs_speed_kmh < maxf(idle_enter - half_h * 0.5, 0.2):
				return PropSpeedTier.IDLE
			return PropSpeedTier.SLOW
		PropSpeedTier.NORMAL:
			if abs_speed_kmh >= fast_enter + half_h:
				return PropSpeedTier.FAST
			if abs_speed_kmh < maxf(normal_enter - half_h, slow_enter):
				if abs_speed_kmh < maxf(idle_enter - half_h * 0.5, 0.2):
					return PropSpeedTier.IDLE
				return PropSpeedTier.SLOW
			return PropSpeedTier.NORMAL
		PropSpeedTier.FAST:
			if abs_speed_kmh < maxf(fast_enter - half_h, normal_enter):
				if abs_speed_kmh < maxf(normal_enter - half_h, slow_enter):
					if abs_speed_kmh < maxf(idle_enter - half_h * 0.5, 0.2):
						return PropSpeedTier.IDLE
					return PropSpeedTier.SLOW
				return PropSpeedTier.NORMAL
			return PropSpeedTier.FAST
		_:
			return PropSpeedTier.IDLE


func _update_propeller_animation(
	tier: PropSpeedTier,
	abs_speed_kmh: float,
	reversing: bool,
	delta: float
) -> void:
	if _prop_anim_player == null:
		return

	if tier == PropSpeedTier.IDLE:
		_prop_speed_scale = move_toward(_prop_speed_scale, 0.0, maxf(prop_decel_smoothing, 0.1) * delta)
		if absf(_prop_speed_scale) < 0.02:
			_prop_speed_scale = 0.0
			_prop_anim_player.speed_scale = 0.0
			if not _prop_paused:
				_prop_anim_player.pause()
				_prop_paused = true
		else:
			_prop_anim_player.speed_scale = _prop_speed_scale
		return

	var target_anim: StringName = _get_prop_anim_for_tier(tier)
	if not _prop_anim_player.has_animation(target_anim):
		return

	var dir_sign: float = -1.0 if reversing else 1.0
	var fine_rate: float = 1.0
	if tier == PropSpeedTier.SLOW:
		var span: float = maxf(prop_speed_normal - prop_speed_slow, 1.0)
		fine_rate = lerpf(0.75, 1.15, clampf((abs_speed_kmh - prop_speed_slow) / span, 0.0, 1.0))
	elif tier == PropSpeedTier.NORMAL:
		var span_n: float = maxf(prop_speed_fast - prop_speed_normal, 1.0)
		fine_rate = lerpf(0.88, 1.15, clampf((abs_speed_kmh - prop_speed_normal) / span_n, 0.0, 1.0))
	else:
		var excess: float = maxf(abs_speed_kmh - prop_speed_fast, 0.0)
		fine_rate = clampf(1.0 + excess / 20.0, 0.95, 1.25)

	var target_scale: float = dir_sign * fine_rate
	_prop_speed_scale = move_toward(_prop_speed_scale, target_scale, maxf(prop_decel_smoothing, 0.1) * delta)
	_prop_anim_player.speed_scale = _prop_speed_scale

	if _current_prop_anim != target_anim:
		var phase: float = 0.0
		if not _current_prop_anim.is_empty() and _prop_anim_player.has_animation(_current_prop_anim):
			var cur_anim_res: Animation = _prop_anim_player.get_animation(_current_prop_anim)
			if cur_anim_res != null and cur_anim_res.length > 0.001:
				phase = fposmod(_prop_anim_player.current_animation_position / cur_anim_res.length, 1.0)

		_current_prop_anim = target_anim
		_prop_paused = false
		_prop_anim_player.play(target_anim, maxf(prop_blend_time, 0.0))
		var target_res: Animation = _prop_anim_player.get_animation(target_anim)
		if target_res != null and target_res.length > 0.001:
			_prop_anim_player.seek(phase * target_res.length, false)
	elif _prop_paused or not _prop_anim_player.is_playing():
		_prop_paused = false
		_prop_anim_player.play(target_anim, maxf(prop_blend_time, 0.0))


func _update_boat_move_animation(tier: PropSpeedTier, reversing: bool) -> void:
	if _move_anim_player == null:
		return
	var target_move: StringName = ANIM_MOVE_IDLE
	if reversing and tier != PropSpeedTier.IDLE:
		target_move = ANIM_MOVE_SLOW
	else:
		match tier:
			PropSpeedTier.SLOW:
				target_move = ANIM_MOVE_SLOW
			PropSpeedTier.NORMAL:
				target_move = ANIM_MOVE_NORMAL
			PropSpeedTier.FAST:
				target_move = ANIM_MOVE_FAST
			_:
				target_move = ANIM_MOVE_IDLE

	if not _move_anim_player.has_animation(target_move):
		return
	if _current_move_anim != target_move or not _move_anim_player.is_playing():
		_current_move_anim = target_move
		_move_anim_player.play(target_move, maxf(boat_move_blend_time, 0.0))


func _get_prop_anim_for_tier(tier: PropSpeedTier) -> StringName:
	match tier:
		PropSpeedTier.SLOW:
			return ANIM_PROP_SLOW
		PropSpeedTier.NORMAL:
			return ANIM_PROP_NORMAL
		PropSpeedTier.FAST:
			return ANIM_PROP_FAST
		_:
			return ANIM_PROP_SLOW


func _find_prop_animation_player() -> AnimationPlayer:
	if _visual_root == null:
		return null
	return _find_node_of_type(_visual_root, AnimationPlayer) as AnimationPlayer


func _prepare_prop_animation_library(anim_player: AnimationPlayer) -> void:
	var lib_names: Array[StringName] = anim_player.get_animation_library_list()
	for lib_name: StringName in lib_names:
		var src_lib: AnimationLibrary = anim_player.get_animation_library(lib_name)
		if src_lib == null:
			continue
		var dup_lib := AnimationLibrary.new()
		for anim_name: StringName in src_lib.get_animation_list():
			var src_anim: Animation = src_lib.get_animation(anim_name)
			if src_anim == null:
				continue
			var dup_anim: Animation = src_anim.duplicate(true) as Animation
			if anim_name in [ANIM_PROP_SLOW, ANIM_PROP_NORMAL, ANIM_PROP_FAST]:
				dup_anim.loop_mode = Animation.LOOP_LINEAR
				for t_idx: int in range(dup_anim.get_track_count()):
					dup_anim.track_set_interpolation_type(t_idx, Animation.INTERPOLATION_LINEAR)
					dup_anim.track_set_interpolation_loop_wrap(t_idx, true)
			dup_lib.add_animation(anim_name, dup_anim)
		anim_player.remove_animation_library(lib_name)
		anim_player.add_animation_library(lib_name, dup_lib)


func _ensure_fallback_prop_animation_player() -> void:
	if _visual_root == null:
		return
	var pivot: Node3D = _find_node_by_name(_visual_root, PROP_PIVOT_NODE_NAME) as Node3D
	if pivot == null:
		return
	var player := AnimationPlayer.new()
	player.name = "FallbackPropAnimationPlayer"
	_visual_root.add_child(player)
	player.root_node = player.get_path_to(_visual_root)
	var track_path: NodePath = NodePath(str(_visual_root.get_path_to(pivot)) + ":rotation")
	var lib := AnimationLibrary.new()
	lib.add_animation(ANIM_PROP_SLOW, _build_fallback_prop_anim(track_path, 0.80))
	lib.add_animation(ANIM_PROP_NORMAL, _build_fallback_prop_anim(track_path, 0.40))
	lib.add_animation(ANIM_PROP_FAST, _build_fallback_prop_anim(track_path, 0.1667))
	player.add_animation_library(&"", lib)
	_prop_anim_player = player


func _build_fallback_prop_anim(track_path: NodePath, duration: float) -> Animation:
	var anim := Animation.new()
	anim.length = duration
	anim.loop_mode = Animation.LOOP_LINEAR
	var t_idx: int = anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(t_idx, track_path)
	anim.track_set_interpolation_type(t_idx, Animation.INTERPOLATION_LINEAR)
	anim.track_set_interpolation_loop_wrap(t_idx, true)
	anim.value_track_set_update_mode(t_idx, Animation.UPDATE_CONTINUOUS)
	for i: int in range(5):
		var frac: float = float(i) / 4.0
		anim.track_insert_key(t_idx, frac * duration, Vector3(frac * TAU, 0.0, 0.0))
	return anim


func _ensure_move_animations() -> void:
	if _move_anim_player == null:
		_move_anim_player = AnimationPlayer.new()
		_move_anim_player.name = "BoatMoveAnimationPlayer"
		add_child(_move_anim_player)

	if _visual_root != null:
		_move_anim_player.root_node = NodePath("../../VisualRoot")

	var has_all: bool = (
		_move_anim_player.has_animation(ANIM_MOVE_IDLE)
		and _move_anim_player.has_animation(ANIM_MOVE_SLOW)
		and _move_anim_player.has_animation(ANIM_MOVE_NORMAL)
		and _move_anim_player.has_animation(ANIM_MOVE_FAST)
	)
	if has_all:
		for anim_name: StringName in [ANIM_MOVE_IDLE, ANIM_MOVE_SLOW, ANIM_MOVE_NORMAL, ANIM_MOVE_FAST]:
			var existing: Animation = _move_anim_player.get_animation(anim_name)
			if existing != null:
				existing.loop_mode = Animation.LOOP_LINEAR
		return

	var lib: AnimationLibrary = (
		_move_anim_player.get_animation_library(&"")
		if _move_anim_player.has_animation_library(&"")
		else AnimationLibrary.new()
	)
	if not lib.has_animation(ANIM_MOVE_IDLE):
		lib.add_animation(ANIM_MOVE_IDLE, _build_boat_move_anim(1.20, 0.0, 0.0, 0.0))
	if not lib.has_animation(ANIM_MOVE_SLOW):
		lib.add_animation(ANIM_MOVE_SLOW, _build_boat_move_anim(0.80, -0.45, 0.004, 0.15))
	if not lib.has_animation(ANIM_MOVE_NORMAL):
		lib.add_animation(ANIM_MOVE_NORMAL, _build_boat_move_anim(0.60, -1.50, 0.009, 0.30))
	if not lib.has_animation(ANIM_MOVE_FAST):
		lib.add_animation(ANIM_MOVE_FAST, _build_boat_move_anim(0.48, -3.00, 0.015, 0.48))
	if not _move_anim_player.has_animation_library(&""):
		_move_anim_player.add_animation_library(&"", lib)


func _build_boat_move_anim(
	duration: float,
	bow_pitch_deg: float,
	vert_amp_m: float,
	roll_amp_deg: float
) -> Animation:
	var anim := Animation.new()
	anim.length = duration
	anim.loop_mode = Animation.LOOP_LINEAR

	var pos_track: int = anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(pos_track, NodePath("BoatVisualPivot:position"))
	anim.track_set_interpolation_type(pos_track, Animation.INTERPOLATION_LINEAR)
	anim.track_set_interpolation_loop_wrap(pos_track, true)
	anim.value_track_set_update_mode(pos_track, Animation.UPDATE_CONTINUOUS)

	var rot_track: int = anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(rot_track, NodePath("BoatVisualPivot:rotation"))
	anim.track_set_interpolation_type(rot_track, Animation.INTERPOLATION_LINEAR)
	anim.track_set_interpolation_loop_wrap(rot_track, true)
	anim.value_track_set_update_mode(rot_track, Animation.UPDATE_CONTINUOUS)

	var pitch_rad: float = deg_to_rad(bow_pitch_deg)
	var roll_rad: float = deg_to_rad(roll_amp_deg)
	var steps: int = 8
	for i: int in range(steps + 1):
		var frac: float = float(i) / float(steps)
		var angle: float = frac * TAU
		var dy: float = sin(angle) * vert_amp_m
		var rx: float = sin(angle + 0.6) * roll_rad
		var rz: float = pitch_rad + sin(angle * 2.0) * deg_to_rad(absf(bow_pitch_deg) * 0.08)
		anim.track_insert_key(pos_track, frac * duration, PIVOT_REST_POS + Vector3(0.0, dy, 0.0))
		anim.track_insert_key(rot_track, frac * duration, Vector3(rx, 0.0, rz))

	return anim


func _find_node_of_type(root: Node, target_type: Variant) -> Node:
	if is_instance_of(root, target_type):
		return root
	for child: Node in root.get_children():
		var found: Node = _find_node_of_type(child, target_type)
		if found != null:
			return found
	return null


func _find_node_by_name(root: Node, target_name: String) -> Node:
	if root.name == target_name:
		return root
	for child: Node in root.get_children():
		var found: Node = _find_node_by_name(child, target_name)
		if found != null:
			return found
	return null


# --- Getters públicos para inspeção e testes ---

func get_current_speed_tier() -> PropSpeedTier:
	return _current_tier


func get_current_speed_tier_name() -> String:
	match _current_tier:
		PropSpeedTier.SLOW:
			return "lento"
		PropSpeedTier.NORMAL:
			return "normal"
		PropSpeedTier.FAST:
			return "rapido"
		_:
			return "parado"


func get_current_prop_animation() -> StringName:
	return _current_prop_anim


func get_current_move_animation() -> StringName:
	return _current_move_anim


func get_prop_speed_scale() -> float:
	return _prop_speed_scale


func is_prop_paused() -> bool:
	return _prop_paused


func is_reversing() -> bool:
	return _is_reversing


func get_prop_animation_player() -> AnimationPlayer:
	return _prop_anim_player


func get_move_animation_player() -> AnimationPlayer:
	return _move_anim_player
