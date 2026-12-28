class_name PlayerVisualController
extends Node3D
## Controlador visual leve do personagem: sincroniza o modelo glTF, animações,
## orientação e o osso Neck_CameraAnchor com a FSM existente sem alterar a física.

const ANIM_IDLE: StringName = &"idle"
const ANIM_WALK: StringName = &"Anim_Walk"
const ANIM_RUN: StringName = &"Anim_Run"
const ANIM_SWIM_IDLE: StringName = &"Anim_Swim_Idle_Base"
const ANIM_SWIM_PROPULSIVE: StringName = &"Anim_Swim_Propulsive"
const ANIM_TREADING_WATER: StringName = &"Anim_Treading_Water"
const ANIM_CLIMB_LADDER: StringName = &"Anim_Climb_Ladder"

const NECK_BONE_NAME: StringName = &"Neck_CameraAnchor"
const HANDS_MESH_NAME: StringName = &"Maos"
const HANDS_MATERIAL_NAME: StringName = &"Mat_Pele_Maos"

@export_group("Animation Blending")
@export var blend_time: float = 0.18
@export var idle_blend_speed: float = 10.0
@export var walk_reference_speed: float = 3.5
@export var run_reference_speed: float = 6.0
@export var idle_speed_threshold: float = 0.12
@export var yaw_follow_speed: float = 18.0

@export_group("State Offsets")
@export var hide_visual_while_piloting: bool = true
@export var swim_neck_alignment_y: float = 1.10
@export var swim_body_back_offset: float = 0.80
@export var swim_tread_speed_threshold: float = 0.25
@export var tread_neck_alignment_y: float = 1.10
@export var tread_body_back_offset: float = 0.14
@export var climb_ladder_vertical_offset: float = -1.04
@export var climb_ladder_back_offset: float = 0.50
@export var model_offset_smoothness: float = 12.0

@export_group("Optional Hooks")
@export var use_propulsive_swim_on_caffeine_boost: bool = false

var _player: Player = null
var _model_root: Node3D = null
var _skeleton: Skeleton3D = null
var _anim_player: AnimationPlayer = null
var _neck_attachment: BoneAttachment3D = null
var _neck_bone_idx: int = -1
var _hips_bone_idx: int = -1
var _hips_rest_origin_skel: Vector3 = Vector3(0.0, 0.92, 0.0)
var _neck_rest_height: float = 1.75
var _swim_model_y_offset: float = 0.0
var _tread_model_y_offset: float = -0.52

var _current_anim: StringName = &""
var _is_climbing: bool = false
var _is_treading_water: bool = false
var _climb_manual_mode: bool = false
var _climb_duration: float = 1.7667
var _climb_elapsed: float = 0.0
var _propulsive_swim_forced: bool = false
var _propulsive_swim_timer: float = 0.0
var _idle_rest_converged: bool = true
var _yaw_initialized: bool = false


func _ready() -> void:
	_player = get_parent() as Player
	_bind_model_references()
	_ensure_hands_vertex_color_material()
	_setup_neck_attachment()
	_cache_rest_metrics()
	_reset_to_clean_rest_pose()
	if _player != null and _player.camera_rig != null:
		rotation.y = _player.camera_rig.get_look_yaw()
		_yaw_initialized = true


func _bind_model_references() -> void:
	_model_root = get_node_or_null(NodePath("Model")) as Node3D
	if _model_root == null:
		for child: Node in get_children():
			if child is Node3D:
				_model_root = child as Node3D
				break
	if _model_root == null:
		return

	_skeleton = _find_node_of_type(_model_root, Skeleton3D) as Skeleton3D
	_anim_player = _find_node_of_type(_model_root, AnimationPlayer) as AnimationPlayer
	if _anim_player != null:
		if not _anim_player.animation_finished.is_connected(_on_animation_finished):
			_anim_player.animation_finished.connect(_on_animation_finished)
		for loop_name: StringName in [ANIM_IDLE, ANIM_WALK, ANIM_RUN, ANIM_SWIM_IDLE, ANIM_SWIM_PROPULSIVE, ANIM_TREADING_WATER]:
			if _anim_player.has_animation(loop_name):
				var loop_anim: Animation = _anim_player.get_animation(loop_name)
				if loop_anim != null:
					loop_anim.loop_mode = Animation.LOOP_LINEAR
		if _anim_player.has_animation(ANIM_CLIMB_LADDER):
			var climb_anim: Animation = _anim_player.get_animation(ANIM_CLIMB_LADDER)
			if climb_anim != null:
				climb_anim.loop_mode = Animation.LOOP_NONE
				if climb_anim.length > 0.01:
					_climb_duration = climb_anim.length


func _ensure_hands_vertex_color_material() -> void:
	if _model_root == null:
		return
	var hands_mesh: MeshInstance3D = _find_mesh_by_name(_model_root, HANDS_MESH_NAME)
	if hands_mesh == null or hands_mesh.mesh == null:
		return
	for s: int in range(hands_mesh.mesh.get_surface_count()):
		var mat: Material = hands_mesh.get_active_material(s)
		if mat is StandardMaterial3D:
			var std_mat: StandardMaterial3D = mat as StandardMaterial3D
			if std_mat.resource_name == String(HANDS_MATERIAL_NAME) or hands_mesh.mesh.get_surface_count() == 1:
				if not std_mat.vertex_color_use_as_albedo:
					var dup: StandardMaterial3D = std_mat.duplicate() as StandardMaterial3D
					dup.vertex_color_use_as_albedo = true
					dup.roughness = 0.85
					hands_mesh.set_surface_override_material(s, dup)


func _setup_neck_attachment() -> void:
	if _skeleton == null:
		return
	_neck_bone_idx = _skeleton.find_bone(String(NECK_BONE_NAME))
	if _neck_bone_idx < 0:
		return
	var existing: BoneAttachment3D = _skeleton.get_node_or_null(NodePath("NeckCameraAttachment")) as BoneAttachment3D
	if existing != null:
		_neck_attachment = existing
	else:
		_neck_attachment = BoneAttachment3D.new()
		_neck_attachment.name = "NeckCameraAttachment"
		_skeleton.add_child(_neck_attachment)
	_neck_attachment.bone_name = String(NECK_BONE_NAME)
	_neck_attachment.bone_idx = _neck_bone_idx


func _cache_rest_metrics() -> void:
	if _skeleton == null or _neck_bone_idx < 0 or _model_root == null:
		return
	var neck_rest_skel: Vector3 = _skeleton.get_bone_global_rest(_neck_bone_idx).origin
	var to_visual: Transform3D = _model_root.transform * _get_skeleton_relative_transform()
	_neck_rest_height = (to_visual * neck_rest_skel).y
	_hips_bone_idx = _skeleton.find_bone("mixamorig:Hips")
	if _hips_bone_idx < 0:
		_hips_bone_idx = _skeleton.find_bone("mixamorig_Hips")
	if _hips_bone_idx < 0:
		_hips_bone_idx = _skeleton.find_bone("Hips")
	if _hips_bone_idx >= 0:
		_hips_rest_origin_skel = _skeleton.get_bone_global_rest(_hips_bone_idx).origin
	# Em Anim_Swim_Idle_Base/Propulsive, o pescoço fica em ~1.10m em espaço local do modelo.
	_swim_model_y_offset = swim_neck_alignment_y - 1.10
	# Em Anim_Treading_Water, o pescoço fica em ~1.62m em espaço local do modelo.
	_tread_model_y_offset = tread_neck_alignment_y - 1.62


func _process(delta: float) -> void:
	if _player == null or _player.state_machine == null:
		return

	if _propulsive_swim_timer > 0.0:
		_propulsive_swim_timer = maxf(_propulsive_swim_timer - delta, 0.0)

	var main_state: PlayerStateMachine.MainState = _player.state_machine.get_main_state()
	var is_piloting: bool = main_state == PlayerStateMachine.MainState.PILOTING
	if _model_root != null:
		_model_root.visible = not (hide_visual_while_piloting and is_piloting)

	_update_visual_yaw(delta)

	if is_piloting:
		if _is_climbing:
			_stop_climb_ladder()
		_is_treading_water = false
		_apply_idle_rest(delta)
		_lerp_model_offset(Vector3.ZERO, delta)
		return

	if main_state == PlayerStateMachine.MainState.CLIMBING_LADDER:
		_is_treading_water = false
		# A posição de mundo é dirigida por StateClimbingLadder no espaço local do barco.
		return

	if main_state == PlayerStateMachine.MainState.SWIMMING:
		if _is_climbing:
			_stop_climb_ladder()
		_update_swimming_animation(delta)
		var swim_offset: Vector3 = (
			Vector3(0.0, _tread_model_y_offset, tread_body_back_offset)
			if _is_treading_water
			else Vector3(0.0, _swim_model_y_offset, swim_body_back_offset)
		)
		_lerp_model_offset(swim_offset, delta)
		return

	# Estado WALKING
	_is_treading_water = false
	if _is_climbing:
		var move_input: Vector2 = _player.get_move_input()
		if move_input.length_squared() > 0.01:
			_stop_climb_ladder()
		else:
			_update_climb_ladder(delta)
			return

	_lerp_model_offset(Vector3.ZERO, delta)
	_update_walking_animation(delta)


func _update_visual_yaw(delta: float) -> void:
	if _player == null or _player.camera_rig == null:
		return
	var target_yaw: float = _player.camera_rig.get_look_yaw()
	if not _yaw_initialized:
		rotation.y = target_yaw
		_yaw_initialized = true
		return
	var alpha: float = 1.0 - exp(-yaw_follow_speed * delta)
	rotation.y = lerp_angle(rotation.y, target_yaw, alpha)


func _lerp_model_offset(target_offset: Vector3, delta: float) -> void:
	if _model_root == null:
		return
	var alpha: float = 1.0 - exp(-model_offset_smoothness * delta)
	_model_root.position = _model_root.position.lerp(target_offset, alpha)


func _update_walking_animation(delta: float) -> void:
	var horiz_speed: float = Vector2(_player.velocity.x, _player.velocity.z).length()
	var sprinting: bool = _player.state_machine.is_sprinting
	if horiz_speed > idle_speed_threshold:
		if sprinting:
			var run_scale: float = clampf(horiz_speed / maxf(run_reference_speed, 0.1), 0.75, 1.5)
			_play_anim(ANIM_RUN, blend_time, run_scale)
		else:
			var walk_scale: float = clampf(horiz_speed / maxf(walk_reference_speed, 0.1), 0.5, 1.8)
			_play_anim(ANIM_WALK, blend_time, walk_scale)
	else:
		_apply_idle_rest(delta)


func _update_swimming_animation(_delta: float) -> void:
	var speed_3d: float = _player.velocity.length()
	var use_propulsive: bool = _propulsive_swim_forced or _propulsive_swim_timer > 0.0
	if not use_propulsive and use_propulsive_swim_on_caffeine_boost:
		use_propulsive = _player.get_move_speed_multiplier() > 1.05

	var has_swim_input: bool = (
		_player.get_move_input().length_squared() > 0.01
		or absf(_player.get_vertical_input()) > 0.01
	)
	if (
		not use_propulsive
		and not has_swim_input
		and speed_3d <= swim_tread_speed_threshold
		and _anim_player != null
		and _anim_player.has_animation(ANIM_TREADING_WATER)
	):
		_is_treading_water = true
		_play_anim(ANIM_TREADING_WATER, blend_time, 1.0)
		return

	_is_treading_water = false
	if use_propulsive:
		var prop_scale: float = clampf(0.95 + speed_3d * 0.04, 0.9, 1.35)
		_play_anim(ANIM_SWIM_PROPULSIVE, blend_time, prop_scale)
	else:
		var idle_scale: float = clampf(0.75 + speed_3d * 0.08, 0.75, 1.15)
		_play_anim(ANIM_SWIM_IDLE, blend_time, idle_scale)


func _update_climb_ladder(delta: float) -> void:
	if _anim_player == null or not _anim_player.has_animation(ANIM_CLIMB_LADDER):
		_stop_climb_ladder()
		return
	if not _climb_manual_mode:
		_climb_elapsed += delta
		var progress: float = clampf(_climb_elapsed / maxf(_climb_duration, 0.05), 0.0, 1.0)
		_apply_climb_offset(progress)
		if progress >= 1.0:
			_stop_climb_ladder()


func _apply_climb_offset(_progress: float) -> void:
	if _model_root == null:
		return
	# Cancela o deslocamento interno de Hips da animação para escalar "no lugar" em torno
	# da origem do Player, que StateClimbingLadder move continuamente no espaço local do barco.
	if _skeleton != null and _hips_bone_idx >= 0:
		var rel_basis: Basis = _model_root.transform.basis * _get_skeleton_relative_transform().basis
		var hips_delta_skel: Vector3 = _skeleton.get_bone_global_pose(_hips_bone_idx).origin - _hips_rest_origin_skel
		_model_root.position = -(rel_basis * hips_delta_skel)
	else:
		_model_root.position = Vector3(0.0, climb_ladder_vertical_offset, climb_ladder_back_offset)


func stop_climb_ladder() -> void:
	_stop_climb_ladder()


func _play_anim(anim_name: StringName, custom_blend: float, speed_scale: float) -> void:
	if _anim_player == null or not _anim_player.has_animation(anim_name):
		return
	_idle_rest_converged = false
	_anim_player.speed_scale = speed_scale
	if _current_anim != anim_name or not _anim_player.is_playing():
		_current_anim = anim_name
		_anim_player.play(anim_name, custom_blend)


func _apply_idle_rest(delta: float) -> void:
	if _anim_player != null and _anim_player.has_animation(ANIM_IDLE):
		_play_anim(ANIM_IDLE, blend_time, 1.0)
		return
	if _anim_player != null and _anim_player.is_playing():
		_anim_player.stop()
	_current_anim = &""
	if _skeleton == null or _idle_rest_converged:
		return

	var alpha: float = 1.0 - exp(-idle_blend_speed * delta)
	var max_diff: float = 0.0
	for i: int in range(_skeleton.get_bone_count()):
		var rest: Transform3D = _skeleton.get_bone_rest(i)
		var cur_pos: Vector3 = _skeleton.get_bone_pose_position(i)
		var cur_rot: Quaternion = _skeleton.get_bone_pose_rotation(i)
		var cur_scl: Vector3 = _skeleton.get_bone_pose_scale(i)
		var next_pos: Vector3 = cur_pos.lerp(rest.origin, alpha)
		var rest_rot: Quaternion = rest.basis.get_rotation_quaternion().normalized()
		var next_rot: Quaternion = cur_rot.slerp(rest_rot, alpha)
		var next_scl: Vector3 = cur_scl.lerp(rest.basis.get_scale(), alpha)
		_skeleton.set_bone_pose_position(i, next_pos)
		_skeleton.set_bone_pose_rotation(i, next_rot)
		_skeleton.set_bone_pose_scale(i, next_scl)

		var pos_diff: float = next_pos.distance_to(rest.origin)
		var rot_diff: float = next_rot.angle_to(rest_rot)
		max_diff = maxf(max_diff, maxf(pos_diff, rot_diff))

	if max_diff < 0.002:
		_skeleton.reset_bone_poses()
		_idle_rest_converged = true


func _reset_to_clean_rest_pose() -> void:
	if _anim_player != null and _anim_player.has_animation(ANIM_IDLE):
		_anim_player.speed_scale = 1.0
		_anim_player.play(ANIM_IDLE, 0.0)
		_current_anim = ANIM_IDLE
		_idle_rest_converged = false
		return
	if _anim_player != null:
		_anim_player.stop()
	if _skeleton != null:
		_skeleton.reset_bone_poses()
	_current_anim = &""
	_idle_rest_converged = true


func _on_animation_finished(anim_name: StringName) -> void:
	if anim_name == ANIM_CLIMB_LADDER and _is_climbing and not _climb_manual_mode:
		_stop_climb_ladder()


func _stop_climb_ladder() -> void:
	_is_climbing = false
	_climb_manual_mode = false
	_climb_elapsed = 0.0
	if _current_anim == ANIM_CLIMB_LADDER:
		_current_anim = &""
		if _anim_player != null:
			_anim_player.stop()
	if _model_root != null:
		_model_root.position = Vector3.ZERO


func _get_skeleton_relative_transform() -> Transform3D:
	if _skeleton == null or _model_root == null:
		return Transform3D.IDENTITY
	var xform: Transform3D = Transform3D.IDENTITY
	var cur: Node = _skeleton
	while cur != null and cur != _model_root:
		if cur is Node3D:
			xform = (cur as Node3D).transform * xform
		cur = cur.get_parent()
	return xform


func _find_node_of_type(node: Node, target_type: Variant) -> Node:
	if is_instance_of(node, target_type):
		return node
	for child: Node in node.get_children():
		var found: Node = _find_node_of_type(child, target_type)
		if found != null:
			return found
	return null


func _find_mesh_by_name(node: Node, target_name: StringName) -> MeshInstance3D:
	if node is MeshInstance3D and node.name == target_name:
		return node as MeshInstance3D
	for child: Node in node.get_children():
		var found: MeshInstance3D = _find_mesh_by_name(child, target_name)
		if found != null:
			return found
	return null


# --- Hooks públicos ---

func play_climb_ladder(duration_override: float = -1.0) -> void:
	if _anim_player == null or not _anim_player.has_animation(ANIM_CLIMB_LADDER):
		return
	var climb_anim: Animation = _anim_player.get_animation(ANIM_CLIMB_LADDER)
	var base_len: float = climb_anim.length if climb_anim != null and climb_anim.length > 0.01 else 1.7667
	_climb_duration = duration_override if duration_override > 0.05 else base_len
	_climb_elapsed = 0.0
	_climb_manual_mode = false
	_is_climbing = true
	_idle_rest_converged = false
	_current_anim = ANIM_CLIMB_LADDER
	_anim_player.speed_scale = base_len / _climb_duration
	_apply_climb_offset(0.0)
	_anim_player.play(ANIM_CLIMB_LADDER, 0.15)


func set_climb_ladder_progress(normalized_progress: float) -> void:
	if _anim_player == null or not _anim_player.has_animation(ANIM_CLIMB_LADDER):
		return
	var climb_anim: Animation = _anim_player.get_animation(ANIM_CLIMB_LADDER)
	var base_len: float = climb_anim.length if climb_anim != null and climb_anim.length > 0.01 else 1.7667
	var p: float = clampf(normalized_progress, 0.0, 1.0)
	_is_climbing = true
	_climb_manual_mode = true
	_idle_rest_converged = false
	_current_anim = ANIM_CLIMB_LADDER
	_anim_player.play(ANIM_CLIMB_LADDER, 0.0, 0.0)
	_anim_player.seek(p * base_len, true)
	_apply_climb_offset(p)


func is_climbing_ladder() -> bool:
	return _is_climbing


func set_propulsive_swim_active(active: bool) -> void:
	_propulsive_swim_forced = active


func trigger_propulsive_swim(duration: float = 1.25) -> void:
	_propulsive_swim_timer = maxf(duration, 0.1)


func get_neck_camera_local_position() -> Vector3:
	if _skeleton == null or _neck_bone_idx < 0 or _model_root == null:
		return Vector3(0.0, _neck_rest_height, 0.0)
	var skel_pos: Vector3 = _skeleton.get_bone_global_pose(_neck_bone_idx).origin
	var visual_pos: Vector3 = (_model_root.transform * _get_skeleton_relative_transform()) * skel_pos
	return transform * visual_pos


func get_neck_rest_height() -> float:
	return _neck_rest_height


func get_skeleton() -> Skeleton3D:
	return _skeleton


func get_animation_player() -> AnimationPlayer:
	return _anim_player


func get_current_animation_name() -> StringName:
	return _current_anim
