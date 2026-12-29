class_name RescueTarget
extends Node3D
## Alvo de resgate subaquático (inclui objetos pesados resgatáveis por transferência de cabo e guincho).

signal tether_attached(target: RescueTarget)
signal winch_started(target: RescueTarget)
signal tether_released(target: RescueTarget, reason: StringName)
signal rescued(target: RescueTarget)

enum TargetState {
	IDLE_SUBMERGED = 0,
	TETHERED = 1,
	WINCHING = 2,
	RESCUED = 3,
}

@export var target_id: StringName = &"heavy_salvage_01"
@export var display_name: String = "Caixa Preta Pesada"
@export var display_name_key: String = "objectives.targets.heavy_black_box"
@export var is_heavy: bool = true
@export var snap_to_seabed_on_ready: bool = true
@export var seabed_rest_offset_y: float = 0.28
@export var interaction_radius: float = 2.2
@export var settle_sink_speed: float = 4.0
@export var stow_on_boat_deck: bool = true
@export var build_default_geometry_if_empty: bool = true
@export var is_surface_floating: bool = false
@export var surface_float_offset_y: float = -0.10

var state: TargetState = TargetState.IDLE_SUBMERGED
var visual_root: Node3D = null
var collision_body: PhysicsBody3D = null
var tether_attach_point: Marker3D = null
var interaction_area: Area3D = null

var _ocean: Ocean = null
var _attached_reel: Node = null
var _initial_global_position: Vector3 = Vector3.ZERO
var _is_settling_to_seabed: bool = false
var _collision_enabled: bool = true
var _collision_bodies: Array[PhysicsBody3D] = []
var _saved_collision_layers: Dictionary = {}
var _collision_shapes: Array[CollisionShape3D] = []


func _ready() -> void:
	add_to_group(&"rescue_target")
	if is_heavy:
		add_to_group(&"heavy_rescue_target_node")

	_ensure_structure()
	_cache_collision_nodes()
	_set_collision_enabled(true)
	_initial_global_position = global_position


func _physics_process(delta: float) -> void:
	if is_surface_floating and (state == TargetState.IDLE_SUBMERGED or state == TargetState.TETHERED):
		if _ocean != null and is_instance_valid(_ocean):
			var wave_target_y: float = _ocean.get_wave_height(global_position) + surface_float_offset_y
			global_position.y = lerpf(global_position.y, wave_target_y, clampf(delta * 8.0, 0.0, 1.0))
		return

	if not _is_settling_to_seabed or state != TargetState.IDLE_SUBMERGED:
		return

	var target_y: float = _initial_global_position.y
	if _ocean != null and is_instance_valid(_ocean):
		target_y = _ocean.get_seabed_height(global_position) + seabed_rest_offset_y

	global_position.y = move_toward(global_position.y, target_y, settle_sink_speed * delta)
	if absf(global_position.y - target_y) <= 0.005:
		global_position.y = target_y
		_is_settling_to_seabed = false


func configure_surface_mode(target_ocean: Ocean, surface_floating: bool) -> void:
	_ocean = target_ocean
	is_surface_floating = surface_floating
	snap_to_seabed_on_ready = not surface_floating
	if surface_floating and _ocean != null and is_instance_valid(_ocean):
		_is_settling_to_seabed = false
		var wave_y: float = _ocean.get_wave_height(global_position) + surface_float_offset_y
		global_position.y = wave_y
		_initial_global_position = global_position
		_ensure_surface_float_ring()


func set_collision_enabled_safe(enabled: bool) -> void:
	_set_collision_enabled(enabled)


func _ensure_surface_float_ring() -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		return
	if visual_root.get_node_or_null(NodePath("SurfaceFloatRing")) != null:
		return
	var ring_mesh := MeshInstance3D.new()
	ring_mesh.name = "SurfaceFloatRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.44
	torus.outer_radius = 0.64
	torus.rings = 10
	torus.ring_segments = 6
	ring_mesh.mesh = torus
	ring_mesh.position = Vector3(0.0, 0.14, 0.0)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.86, 0.36, 0.14, 1.0)
	ring_mat.roughness = 0.68
	ring_mesh.material_override = ring_mat
	visual_root.add_child(ring_mesh)


func can_attach_tether() -> bool:
	return is_heavy and state == TargetState.IDLE_SUBMERGED


func is_tethered() -> bool:
	return state == TargetState.TETHERED or state == TargetState.WINCHING


func is_winching() -> bool:
	return state == TargetState.WINCHING


func is_rescued() -> bool:
	return state == TargetState.RESCUED


func is_collision_enabled() -> bool:
	return _collision_enabled


func get_display_name() -> String:
	if not display_name_key.is_empty():
		return LocalizationManager.t(display_name_key, {}, display_name)
	return display_name


func get_tether_attach_node() -> Node3D:
	if tether_attach_point != null and is_instance_valid(tether_attach_point):
		return tether_attach_point
	return self


func get_tether_attach_global_position() -> Vector3:
	return get_tether_attach_node().global_position


func snap_to_seabed(target_ocean: Ocean, boat_ref: Boat = null, max_reach_distance: float = 0.0) -> void:
	_ocean = target_ocean
	if state != TargetState.IDLE_SUBMERGED or _ocean == null or not is_instance_valid(_ocean):
		return

	if is_surface_floating:
		global_position.y = _ocean.get_wave_height(global_position) + surface_float_offset_y
		_initial_global_position = global_position
		_is_settling_to_seabed = false
		return

	var target_pos: Vector3 = global_position
	var seabed_y: float = _ocean.get_seabed_height(target_pos)
	target_pos.y = seabed_y + seabed_rest_offset_y

	if boat_ref != null and is_instance_valid(boat_ref) and max_reach_distance > 0.0:
		var anchor_pos: Vector3 = boat_ref.get_tether_anchor_global_position()
		if anchor_pos.distance_to(target_pos) > max_reach_distance:
			var horiz := Vector2(target_pos.x - anchor_pos.x, target_pos.z - anchor_pos.z)
			if horiz.length_squared() <= 0.0001:
				horiz = Vector2(1.0, 0.0)
			else:
				horiz = horiz.normalized()

			var dy: float = absf(anchor_pos.y - target_pos.y)
			var max_horiz: float = maxf(
				sqrt(maxf(max_reach_distance * max_reach_distance - dy * dy, 0.0)),
				2.5
			)
			for attempt: int in range(5):
				var test_horiz: float = max_horiz * pow(0.65, float(attempt))
				var cand_x: float = anchor_pos.x + horiz.x * test_horiz
				var cand_z: float = anchor_pos.z + horiz.y * test_horiz
				var cand_y: float = _ocean.get_seabed_height(Vector3(cand_x, 0.0, cand_z)) + seabed_rest_offset_y
				target_pos = Vector3(cand_x, cand_y, cand_z)
				if anchor_pos.distance_to(target_pos) <= max_reach_distance:
					break

	global_position = target_pos
	_initial_global_position = global_position


func on_tether_attached(reel: Node) -> void:
	if state == TargetState.RESCUED:
		return
	state = TargetState.TETHERED
	_attached_reel = reel
	_is_settling_to_seabed = false
	_set_collision_enabled(true)
	tether_attached.emit(self)


func on_winch_started() -> void:
	if state == TargetState.RESCUED:
		return
	state = TargetState.WINCHING
	_is_settling_to_seabed = false
	# Desativa a colisão durante o içamento para evitar travamento no fundo, pedras ou casco.
	_set_collision_enabled(false)
	winch_started.emit(self)


func on_tether_released(reason: StringName) -> void:
	if state == TargetState.RESCUED:
		return
	state = TargetState.IDLE_SUBMERGED
	_attached_reel = null
	_set_collision_enabled(true)
	if interaction_area != null and is_instance_valid(interaction_area):
		interaction_area.monitorable = true

	if is_surface_floating:
		_is_settling_to_seabed = false
	else:
		var rest_y: float = _initial_global_position.y
		if _ocean != null and is_instance_valid(_ocean):
			rest_y = _ocean.get_seabed_height(global_position) + seabed_rest_offset_y
		_is_settling_to_seabed = global_position.y > rest_y + 0.05

	tether_released.emit(self, reason)


func on_rescued(target_boat: Boat, stow_slot: int = 0) -> void:
	state = TargetState.RESCUED
	_attached_reel = null
	_is_settling_to_seabed = false

	if interaction_area != null and is_instance_valid(interaction_area):
		interaction_area.monitorable = false
		interaction_area.monitoring = false

	if stow_on_boat_deck and target_boat != null and is_instance_valid(target_boat):
		if get_parent() != target_boat:
			reparent(target_boat, false)
		position = target_boat.get_heavy_cargo_stow_local_position(stow_slot, seabed_rest_offset_y)
		rotation = Vector3.ZERO

	_set_collision_enabled(true)

	rescued.emit(self)


func _ensure_structure() -> void:
	visual_root = get_node_or_null(NodePath("VisualRoot")) as Node3D
	collision_body = get_node_or_null(NodePath("CollisionBody")) as PhysicsBody3D
	tether_attach_point = get_node_or_null(NodePath("TetherAttachPoint")) as Marker3D
	interaction_area = get_node_or_null(NodePath("InteractionArea")) as Area3D

	if visual_root == null and build_default_geometry_if_empty:
		visual_root = _build_default_visual()
		add_child(visual_root)

	if collision_body == null and build_default_geometry_if_empty:
		collision_body = _build_default_collision_body()
		add_child(collision_body)

	if tether_attach_point == null:
		tether_attach_point = Marker3D.new()
		tether_attach_point.name = "TetherAttachPoint"
		tether_attach_point.position = Vector3(0.0, 0.30, 0.0)
		add_child(tether_attach_point)

	if interaction_area == null:
		interaction_area = _build_default_interaction_area()
		add_child(interaction_area)
	else:
		if is_heavy and not interaction_area.is_in_group(&"heavy_rescue_target"):
			interaction_area.add_to_group(&"heavy_rescue_target")
		interaction_area.set_meta(&"rescue_target", self)


func _build_default_visual() -> Node3D:
	var root := Node3D.new()
	root.name = "VisualRoot"

	var crate_mat := StandardMaterial3D.new()
	crate_mat.albedo_color = Color(0.76, 0.34, 0.14, 1.0)
	crate_mat.roughness = 0.72
	crate_mat.metallic = 0.18

	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.24, 0.27, 0.30, 1.0)
	metal_mat.roughness = 0.48
	metal_mat.metallic = 0.72

	var led_mat := StandardMaterial3D.new()
	led_mat.albedo_color = Color(0.95, 0.62, 0.18, 1.0)
	led_mat.emission_enabled = true
	led_mat.emission = Color(0.95, 0.56, 0.14, 1.0)
	led_mat.emission_energy_multiplier = 1.4

	var body_mesh := MeshInstance3D.new()
	body_mesh.name = "CrateMesh"
	var box := BoxMesh.new()
	box.size = Vector3(0.62, 0.48, 0.62)
	body_mesh.mesh = box
	body_mesh.material_override = crate_mat
	root.add_child(body_mesh)

	var strap_mesh := MeshInstance3D.new()
	strap_mesh.name = "MetalStrapMesh"
	var strap_box := BoxMesh.new()
	strap_box.size = Vector3(0.65, 0.10, 0.65)
	strap_mesh.mesh = strap_box
	strap_mesh.material_override = metal_mat
	root.add_child(strap_mesh)

	var shackle_mesh := MeshInstance3D.new()
	shackle_mesh.name = "ShackleMesh"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.045
	torus.outer_radius = 0.075
	torus.rings = 8
	torus.ring_segments = 6
	shackle_mesh.mesh = torus
	shackle_mesh.position = Vector3(0.0, 0.27, 0.0)
	shackle_mesh.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	shackle_mesh.material_override = metal_mat
	root.add_child(shackle_mesh)

	var beacon_strip := MeshInstance3D.new()
	beacon_strip.name = "LocalAmberBeacon"
	var beacon_box := BoxMesh.new()
	beacon_box.size = Vector3(0.14, 0.05, 0.14)
	beacon_strip.mesh = beacon_box
	beacon_strip.position = Vector3(0.18, 0.25, 0.18)
	beacon_strip.material_override = led_mat
	root.add_child(beacon_strip)

	# Luz curta puramente local para leitura visual de proximidade no fundo sem violar docs/alma.md.
	var local_light := OmniLight3D.new()
	local_light.name = "LocalSalvageLight"
	local_light.position = Vector3(0.0, 0.36, 0.0)
	local_light.light_color = Color(0.95, 0.60, 0.18, 1.0)
	local_light.light_energy = 0.55
	local_light.omni_range = 3.2
	local_light.omni_attenuation = 1.6
	root.add_child(local_light)

	return root


func _build_default_collision_body() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "CollisionBody"
	body.collision_layer = 1
	body.collision_mask = 0

	var col_shape := CollisionShape3D.new()
	col_shape.name = "CollisionShape3D"
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(0.62, 0.48, 0.62)
	col_shape.shape = box_shape
	body.add_child(col_shape)
	return body


func _build_default_interaction_area() -> Area3D:
	var area := Area3D.new()
	area.name = "InteractionArea"
	area.collision_layer = 1
	area.collision_mask = 0
	area.monitoring = false
	area.monitorable = true
	if is_heavy:
		area.add_to_group(&"heavy_rescue_target")
	area.set_meta(&"rescue_target", self)

	var col_shape := CollisionShape3D.new()
	col_shape.name = "CollisionShape3D"
	var sphere := SphereShape3D.new()
	sphere.radius = maxf(interaction_radius, 0.8)
	col_shape.shape = sphere
	area.add_child(col_shape)
	return area


func _cache_collision_nodes() -> void:
	_collision_bodies.clear()
	_saved_collision_layers.clear()
	_collision_shapes.clear()
	_collect_collision_nodes_recursive(self)


func _collect_collision_nodes_recursive(node: Node) -> void:
	if node == interaction_area:
		return
	if node is PhysicsBody3D:
		var pb: PhysicsBody3D = node as PhysicsBody3D
		_collision_bodies.append(pb)
		_saved_collision_layers[pb.get_instance_id()] = pb.collision_layer
	elif node is CollisionShape3D and node.get_parent() is PhysicsBody3D:
		_collision_shapes.append(node as CollisionShape3D)

	for child: Node in node.get_children():
		_collect_collision_nodes_recursive(child)


func _set_collision_enabled(enabled: bool) -> void:
	_collision_enabled = enabled
	for pb: PhysicsBody3D in _collision_bodies:
		if not is_instance_valid(pb):
			continue
		if enabled:
			var saved_layer: int = int(_saved_collision_layers.get(pb.get_instance_id(), 1))
			pb.collision_layer = saved_layer if saved_layer != 0 else 1
		else:
			pb.collision_layer = 0
	for col_shape: CollisionShape3D in _collision_shapes:
		if is_instance_valid(col_shape):
			col_shape.disabled = not enabled

