class_name TetherReel
extends Node3D
## Carretel elástico estável ativado exclusivamente pelo CollisionShape3D de TetherWinchArea.

signal player_entered_reel(player_body: Node3D)
signal player_exited_reel(player_body: Node3D)
signal heavy_target_attached(target: RescueTarget)
signal heavy_target_winch_started(target: RescueTarget)
signal heavy_target_rescued(target: RescueTarget)
signal heavy_target_detached(target: RescueTarget, reason: StringName)

enum AttachmentMode {
	DETACHED = 0,
	PLAYER = 1,
	HEAVY_TARGET = 2,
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
var attached_heavy_target: RescueTarget = null
var is_winching_heavy_target: bool = false

var _rope_points: PackedVector3Array = PackedVector3Array()
var _attach_target: Node3D = null
var _player_attach_target: Node3D = null
var _boat: Boat = null
var _rescued_stow_count: int = 0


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
	_reset_rope_chain()
	set_linked(false)


func _process(_delta: float) -> void:
	if not is_linked or _attach_target == null or not is_instance_valid(_attach_target):
		return
	var live_attach: Vector3 = _attach_target.global_position
	var live_anchor: Vector3 = get_anchor_global_position()
	_rope_points = _build_guided_rope_points(live_anchor, live_attach)
	_redraw_deployed_rope()


func _physics_process(delta: float) -> void:
	if attachment_mode != AttachmentMode.HEAVY_TARGET:
		return
	if attached_heavy_target == null or not is_instance_valid(attached_heavy_target):
		force_release_all(&"target_invalid")
		return

	if is_winching_heavy_target:
		var pull_goal: Vector3 = get_heavy_winch_pull_target_global_position()
		var attach_world: Vector3 = attached_heavy_target.get_tether_attach_global_position()
		var attach_offset: Vector3 = attach_world - attached_heavy_target.global_position
		var target_origin_goal: Vector3 = pull_goal - attach_offset

		attached_heavy_target.global_position = attached_heavy_target.global_position.move_toward(
			target_origin_goal,
			heavy_winch_speed * delta
		)
		var current_basis: Basis = attached_heavy_target.global_transform.basis.orthonormalized()
		attached_heavy_target.global_transform.basis = current_basis.slerp(
			Basis.IDENTITY,
			minf(delta * 4.0, 1.0)
		)

		var new_attach: Vector3 = attached_heavy_target.get_tether_attach_global_position()
		step_rope_simulation(new_attach, delta)
		if new_attach.distance_to(pull_goal) <= heavy_winch_arrival_distance:
			_complete_heavy_winch_rescue()
	else:
		step_rope_simulation(attached_heavy_target.get_tether_attach_global_position(), delta)


func set_player_attach_target(target_node: Node3D) -> void:
	_player_attach_target = target_node
	if attachment_mode != AttachmentMode.HEAVY_TARGET:
		_attach_target = target_node


func set_attach_target(target_node: Node3D) -> void:
	_attach_target = target_node
	if attachment_mode != AttachmentMode.HEAVY_TARGET and _player_attach_target == null:
		_player_attach_target = target_node


func attach_to_heavy_target(target: RescueTarget) -> bool:
	if target == null or not is_instance_valid(target) or not target.can_attach_tether():
		return false
	if attachment_mode == AttachmentMode.HEAVY_TARGET and attached_heavy_target != null and attached_heavy_target != target:
		return false

	attachment_mode = AttachmentMode.HEAVY_TARGET
	attached_heavy_target = target
	is_winching_heavy_target = false
	is_linked = true
	_attach_target = target.get_tether_attach_node()

	target.on_tether_attached(self)
	step_rope_simulation(target.get_tether_attach_global_position(), 0.0)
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

	is_winching_heavy_target = true
	attached_heavy_target.on_winch_started()
	heavy_target_winch_started.emit(attached_heavy_target)
	return true


func detach_heavy_target(reason: StringName = &"detached") -> void:
	force_release_all(reason)


func force_release_all(reason: StringName = &"reset") -> void:
	var prev_target: RescueTarget = attached_heavy_target
	attached_heavy_target = null
	is_winching_heavy_target = false
	attachment_mode = AttachmentMode.DETACHED
	is_linked = false
	_attach_target = _player_attach_target

	current_length = 0.0
	stretch_ratio = 0.0
	current_color = base_rope_color
	_update_spool_state_and_mesh(0.0, true)
	if rope_mesh != null:
		rope_mesh.visible = false
	if _rope_immediate_mesh != null:
		_rope_immediate_mesh.clear_surfaces()

	if prev_target != null and is_instance_valid(prev_target):
		prev_target.on_tether_released(reason)
		heavy_target_detached.emit(prev_target, reason)


func _complete_heavy_winch_rescue() -> void:
	var rescued_target: RescueTarget = attached_heavy_target
	attached_heavy_target = null
	is_winching_heavy_target = false
	attachment_mode = AttachmentMode.DETACHED
	is_linked = false
	_attach_target = _player_attach_target

	current_length = 0.0
	stretch_ratio = 0.0
	current_color = base_rope_color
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
	_update_spool_state_and_mesh(current_length, true)


func set_linked(linked: bool) -> void:
	if attachment_mode == AttachmentMode.HEAVY_TARGET:
		# Mantém o cabo preso ao objeto pesado mesmo quando o jogador transiciona de estado.
		return
	is_linked = linked
	if not linked:
		attachment_mode = AttachmentMode.DETACHED
		current_length = 0.0
		stretch_ratio = 0.0
		current_color = base_rope_color
		_update_spool_state_and_mesh(0.0, true)
		if rope_mesh != null:
			rope_mesh.visible = false
		if _rope_immediate_mesh != null:
			_rope_immediate_mesh.clear_surfaces()
	else:
		attachment_mode = AttachmentMode.PLAYER
		if _player_attach_target != null and is_instance_valid(_player_attach_target):
			_attach_target = _player_attach_target
		_update_spool_state_and_mesh(current_length, true)


func get_reel_center_global_position() -> Vector3:
	return global_position


func get_anchor_global_position() -> Vector3:
	if anchor_point != null:
		return anchor_point.global_position
	return global_position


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


func step_rope_simulation(player_attach_world: Vector3, _delta: float) -> void:
	# Distância medida a partir do centro fixo do carretel para eliminar realimentação na rotação.
	var reel_center: Vector3 = get_reel_center_global_position()
	var dist: float = reel_center.distance_to(player_attach_world)
	current_length = dist
	stretch_ratio = clampf(dist / maxf(max_length, 0.1), 0.0, 1.0)
	current_color = evaluate_rope_color(stretch_ratio)

	_update_spool_state_and_mesh(dist, false)

	if not is_linked:
		return

	_rope_points = _build_guided_rope_points(get_anchor_global_position(), player_attach_world)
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

	waypoints.append(attach_world)

	var sampled: PackedVector3Array = _sample_polyline(waypoints, ROPE_NODE_COUNT)
	var sag_max: float = (1.0 - stretch_ratio) * 0.30
	var boat_ref: Boat = _boat if _boat != null else _resolve_boat()
	var hull_aabb: AABB = boat_ref.get_hull_aabb_local() if boat_ref != null else AABB()
	var cabin_aabb: AABB = boat_ref.get_cabin_aabb_local() if boat_ref != null else AABB()
	var deck_y: float = boat_ref.get_deck_floor_y_local() if boat_ref != null else 0.0
	var aft_min_x: float = cabin_aabb.end.x - 0.15
	var aft_max_x: float = hull_aabb.end.x - 0.12
	var hull_center_z: float = hull_aabb.get_center().z
	var deck_half_z: float = maxf(hull_aabb.size.z * 0.5 - 0.07, 0.3)
	var deck_clamp_y: float = deck_y + 0.03

	for i: int in range(1, ROPE_NODE_COUNT - 1):
		var t: float = float(i) / float(ROPE_NODE_COUNT - 1)
		var pt: Vector3 = sampled[i]
		if guide_locals.is_empty():
			pt.y -= sag_max * sin(t * PI)
		elif t > 0.55:
			var free_t: float = (t - 0.55) / 0.45
			pt.y -= sag_max * 0.8 * sin(free_t * PI)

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
	sampled[ROPE_NODE_COUNT - 1] = attach_world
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

	# Orientação aplicada exclusivamente no eixo local X do carretel (sem drift nem eixos tortos).
	if coil_pivot != null:
		coil_pivot.transform = Transform3D(Basis(Vector3.RIGHT, _spool_rotation_radians), Vector3.ZERO)

	if anchor_point != null:
		if is_spool_empty():
			anchor_point.position = Vector3(0.0, 0.0, -(base_layer_radius + rope_radius))
		else:
			anchor_point.position = Vector3(exit_x, 0.0, -(top_layer_radius + rope_radius))

	if _spool_material != null:
		_spool_material.albedo_color = base_rope_color.lerp(current_color, ratio)

	if force_rebuild or absf(_remaining_turns - _last_built_turns) >= COIL_REBUILD_EPSILON_TURNS:
		_last_built_turns = _remaining_turns
		_rebuild_spool_mesh(_remaining_length)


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
	if not is_linked or _rope_points.size() < 2:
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
