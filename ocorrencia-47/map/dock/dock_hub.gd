class_name DockHub
extends Node3D
## Cais/Hub fixo modular: plataforma low poly, estacas até o fundo, luz quente fora de WaterLightInfluence e zona segura.

const DOCK_VENDOR_SCRIPT := preload("res://map/dock/dock_vendor_npc.gd")
const DECK_TOP_Y: float = 1.05
const DECK_SIZE: Vector3 = Vector3(10.0, 0.35, 5.2)

@export var berth_max_distance: float = 12.5
@export var berth_max_speed: float = 2.4
@export var fear_relief_radius: float = 12.0
@export var calm_zone_inner_radius: float = 10.0
@export var calm_zone_outer_radius: float = 24.0

@onready var visual_root: Node3D = get_node_or_null(NodePath("VisualRoot")) as Node3D
@onready var collision_body: StaticBody3D = get_node_or_null(NodePath("CollisionBody")) as StaticBody3D
@onready var vendor_anchor: Node3D = get_node_or_null(NodePath("VendorAnchor")) as Node3D
@onready var mission_board_anchor: Node3D = get_node_or_null(NodePath("MissionBoardAnchor")) as Node3D
@onready var berth_point: Marker3D = get_node_or_null(NodePath("DockBerthPoint")) as Marker3D
@onready var disembark_point: Marker3D = get_node_or_null(NodePath("DisembarkPoint")) as Marker3D
@onready var safe_zone_area: Area3D = get_node_or_null(NodePath("SafeZoneArea")) as Area3D
@onready var berth_area: Area3D = get_node_or_null(NodePath("DockBerthArea")) as Area3D
@onready var mission_board_area: Area3D = get_node_or_null(NodePath("MissionBoardArea")) as Area3D

var _pilings: Array[MeshInstance3D] = []
var _vendor_npc: DockVendorNPC = null
var _bodies_in_safe_zone: Array[Node3D] = []
var _dock_lantern: OmniLight3D = null


func _ready() -> void:
	add_to_group(&"dock_hub")
	_ensure_structure()
	_build_placeholder_visual_if_empty()
	_build_collision_if_empty()
	_setup_vendor_npc()
	_setup_areas()


func _ensure_structure() -> void:
	if visual_root == null:
		visual_root = Node3D.new()
		visual_root.name = "VisualRoot"
		add_child(visual_root)
	if collision_body == null:
		collision_body = StaticBody3D.new()
		collision_body.name = "CollisionBody"
		collision_body.collision_layer = 1
		collision_body.collision_mask = 0
		add_child(collision_body)
	if vendor_anchor == null:
		vendor_anchor = Node3D.new()
		vendor_anchor.name = "VendorAnchor"
		vendor_anchor.position = Vector3(-2.6, DECK_TOP_Y, -1.2)
		add_child(vendor_anchor)
	if mission_board_anchor == null:
		mission_board_anchor = Node3D.new()
		mission_board_anchor.name = "MissionBoardAnchor"
		mission_board_anchor.position = Vector3(2.4, DECK_TOP_Y, -1.35)
		add_child(mission_board_anchor)
	if berth_point == null:
		berth_point = Marker3D.new()
		berth_point.name = "DockBerthPoint"
		berth_point.position = Vector3(0.0, 0.0, 5.4)
		add_child(berth_point)
	if disembark_point == null:
		disembark_point = Marker3D.new()
		disembark_point.name = "DisembarkPoint"
		disembark_point.position = Vector3(0.0, DECK_TOP_Y + 0.05, 1.5)
		add_child(disembark_point)


func _build_placeholder_visual_if_empty() -> void:
	if visual_root.get_child_count() > 0:
		_collect_existing_pilings(visual_root)
		return

	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.32, 0.25, 0.19, 1.0)
	wood_mat.roughness = 0.88

	var dark_wood_mat := StandardMaterial3D.new()
	dark_wood_mat.albedo_color = Color(0.20, 0.16, 0.13, 1.0)
	dark_wood_mat.roughness = 0.92

	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.24, 0.27, 0.30, 1.0)
	metal_mat.metallic = 0.55
	metal_mat.roughness = 0.62

	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = Color(0.22, 0.29, 0.34, 1.0)
	roof_mat.roughness = 0.80

	var paper_mat := StandardMaterial3D.new()
	paper_mat.albedo_color = Color(0.76, 0.72, 0.62, 1.0)
	paper_mat.roughness = 0.92

	var lantern_mat := StandardMaterial3D.new()
	lantern_mat.albedo_color = Color(0.95, 0.74, 0.38, 1.0)
	lantern_mat.emission_enabled = true
	lantern_mat.emission = Color(0.95, 0.72, 0.36, 1.0)
	lantern_mat.emission_energy_multiplier = 2.0

	# Plataforma principal.
	var deck := MeshInstance3D.new()
	deck.name = "DockDeck"
	var deck_box := BoxMesh.new()
	deck_box.size = DECK_SIZE
	deck.mesh = deck_box
	deck.position = Vector3(0.0, DECK_TOP_Y - DECK_SIZE.y * 0.5, 0.0)
	deck.material_override = wood_mat
	visual_root.add_child(deck)

	# Avental/rampa frontal de desembarque (+Z).
	var apron := MeshInstance3D.new()
	apron.name = "BoardingApron"
	var apron_box := BoxMesh.new()
	apron_box.size = Vector3(3.2, 0.20, 0.90)
	apron.mesh = apron_box
	apron.position = Vector3(0.0, 0.86, DECK_SIZE.z * 0.5 + 0.35)
	apron.rotation = Vector3(deg_to_rad(14.0), 0.0, 0.0)
	apron.material_override = wood_mat
	visual_root.add_child(apron)

	# 8 pilares/estacas que serão estendidos até o fundo marinho real.
	_pilings.clear()
	var x_offsets: Array[float] = [-4.4, -1.5, 1.5, 4.4]
	var z_offsets: Array[float] = [-2.1, 2.1]
	var p_idx: int = 0
	for px: float in x_offsets:
		for pz: float in z_offsets:
			var piling := MeshInstance3D.new()
			piling.name = "DockPiling_%d" % p_idx
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.20
			cyl.bottom_radius = 0.22
			cyl.height = 10.0
			cyl.radial_segments = 8
			piling.mesh = cyl
			piling.position = Vector3(px, DECK_TOP_Y - 5.0, pz)
			piling.material_override = dark_wood_mat
			visual_root.add_child(piling)
			_pilings.append(piling)
			p_idx += 1

	# 4 cabeços de amarração na borda de atracação.
	for bx: float in [-4.0, -1.8, 1.8, 4.0]:
		var bollard := MeshInstance3D.new()
		bollard.name = "Bollard_%.1f" % bx
		var b_cyl := CylinderMesh.new()
		b_cyl.top_radius = 0.14
		b_cyl.bottom_radius = 0.16
		b_cyl.height = 0.44
		b_cyl.radial_segments = 8
		bollard.mesh = b_cyl
		bollard.position = Vector3(bx, DECK_TOP_Y + 0.22, DECK_SIZE.z * 0.5 - 0.35)
		bollard.material_override = metal_mat
		visual_root.add_child(bollard)

	# Abrigo/banca simples para o NPC vendedor.
	var booth := Node3D.new()
	booth.name = "VendorBooth"
	booth.position = vendor_anchor.position
	visual_root.add_child(booth)

	var counter := MeshInstance3D.new()
	counter.name = "VendorCounter"
	var counter_box := BoxMesh.new()
	counter_box.size = Vector3(2.2, 0.90, 0.65)
	counter.mesh = counter_box
	counter.position = Vector3(0.0, 0.45, 0.62)
	counter.material_override = wood_mat
	booth.add_child(counter)

	var roof := MeshInstance3D.new()
	roof.name = "VendorRoof"
	var roof_box := BoxMesh.new()
	roof_box.size = Vector3(2.8, 0.14, 1.9)
	roof.mesh = roof_box
	roof.position = Vector3(0.0, 2.35, 0.15)
	roof.rotation = Vector3(deg_to_rad(8.0), 0.0, 0.0)
	roof.material_override = roof_mat
	booth.add_child(roof)

	for sx: float in [-1.15, 1.15]:
		var post := MeshInstance3D.new()
		post.name = "BoothPost_%.1f" % sx
		var post_box := BoxMesh.new()
		post_box.size = Vector3(0.12, 2.35, 0.12)
		post.mesh = post_box
		post.position = Vector3(sx, 1.175, 0.72)
		post.material_override = dark_wood_mat
		booth.add_child(post)

	# Estrutura do Quadro de Missões.
	var board := Node3D.new()
	board.name = "MissionBoardStructure"
	board.position = mission_board_anchor.position
	visual_root.add_child(board)

	var board_panel := MeshInstance3D.new()
	board_panel.name = "BoardPanel"
	var bp_box := BoxMesh.new()
	bp_box.size = Vector3(2.0, 1.25, 0.12)
	board_panel.mesh = bp_box
	board_panel.position = Vector3(0.0, 1.55, 0.0)
	board_panel.material_override = dark_wood_mat
	board.add_child(board_panel)

	for bx_off: float in [-0.55, 0.0, 0.55]:
		var sheet := MeshInstance3D.new()
		sheet.name = "ContractSheet_%.2f" % bx_off
		var sh_box := BoxMesh.new()
		sh_box.size = Vector3(0.42, 0.56, 0.02)
		sheet.mesh = sh_box
		sheet.position = Vector3(bx_off, 1.55, 0.075)
		sheet.material_override = paper_mat
		board.add_child(sheet)

	for bpx: float in [-0.88, 0.88]:
		var leg := MeshInstance3D.new()
		leg.name = "BoardLeg_%.2f" % bpx
		var leg_box := BoxMesh.new()
		leg_box.size = Vector3(0.12, 2.15, 0.12)
		leg.mesh = leg_box
		leg.position = Vector3(bpx, 1.075, 0.0)
		leg.material_override = dark_wood_mat
		board.add_child(leg)

	# Poste com luz quente âmbar/fosca — SOMENTE em fear_light_source (fora de WaterLightInfluence).
	var lamp_post := MeshInstance3D.new()
	lamp_post.name = "DockLampPost"
	var lp_cyl := CylinderMesh.new()
	lp_cyl.top_radius = 0.07
	lp_cyl.bottom_radius = 0.10
	lp_cyl.height = 3.2
	lp_cyl.radial_segments = 8
	lamp_post.mesh = lp_cyl
	lamp_post.position = Vector3(-0.1, DECK_TOP_Y + 1.6, -2.0)
	lamp_post.material_override = metal_mat
	visual_root.add_child(lamp_post)

	var lamp_bulb := MeshInstance3D.new()
	lamp_bulb.name = "DockLampBulb"
	var bulb_sphere := SphereMesh.new()
	bulb_sphere.radius = 0.16
	bulb_sphere.height = 0.32
	bulb_sphere.radial_segments = 8
	bulb_sphere.rings = 4
	lamp_bulb.mesh = bulb_sphere
	lamp_bulb.position = Vector3(-0.1, DECK_TOP_Y + 3.25, -1.85)
	lamp_bulb.material_override = lantern_mat
	visual_root.add_child(lamp_bulb)

	_dock_lantern = OmniLight3D.new()
	_dock_lantern.name = "DockSafeLantern"
	_dock_lantern.position = Vector3(-0.1, DECK_TOP_Y + 3.20, -1.75)
	_dock_lantern.light_color = Color(0.95, 0.72, 0.38, 1.0)
	_dock_lantern.light_energy = 1.4
	_dock_lantern.light_specular = 0.0
	_dock_lantern.omni_range = 11.0
	_dock_lantern.omni_attenuation = 1.25
	_dock_lantern.add_to_group(&"fear_light_source")
	_dock_lantern.set_meta(&"fear_relief_radius", fear_relief_radius)
	visual_root.add_child(_dock_lantern)


func _collect_existing_pilings(root_node: Node) -> void:
	_pilings.clear()
	for child: Node in root_node.get_children():
		if child is MeshInstance3D and child.name.begins_with("DockPiling_"):
			_pilings.append(child as MeshInstance3D)


func _build_collision_if_empty() -> void:
	if collision_body.get_child_count() > 0:
		return
	collision_body.collision_layer = 1
	collision_body.collision_mask = 0

	var deck_col := CollisionShape3D.new()
	deck_col.name = "DeckCollision"
	var deck_shape := BoxShape3D.new()
	deck_shape.size = DECK_SIZE
	deck_col.shape = deck_shape
	deck_col.position = Vector3(0.0, DECK_TOP_Y - DECK_SIZE.y * 0.5, 0.0)
	collision_body.add_child(deck_col)

	var apron_col := CollisionShape3D.new()
	apron_col.name = "ApronCollision"
	var apron_shape := BoxShape3D.new()
	apron_shape.size = Vector3(3.2, 0.20, 0.90)
	apron_col.shape = apron_shape
	apron_col.position = Vector3(0.0, 0.86, DECK_SIZE.z * 0.5 + 0.35)
	apron_col.rotation = Vector3(deg_to_rad(14.0), 0.0, 0.0)
	collision_body.add_child(apron_col)

	var counter_col := CollisionShape3D.new()
	counter_col.name = "VendorCounterCollision"
	var counter_shape := BoxShape3D.new()
	counter_shape.size = Vector3(2.2, 0.90, 0.65)
	counter_col.shape = counter_shape
	counter_col.position = vendor_anchor.position + Vector3(0.0, 0.45, 0.62)
	collision_body.add_child(counter_col)

	var board_col := CollisionShape3D.new()
	board_col.name = "MissionBoardCollision"
	var board_shape := BoxShape3D.new()
	board_shape.size = Vector3(2.0, 1.8, 0.20)
	board_col.shape = board_shape
	board_col.position = mission_board_anchor.position + Vector3(0.0, 0.9, 0.0)
	collision_body.add_child(board_col)


func _setup_vendor_npc() -> void:
	_vendor_npc = vendor_anchor.get_node_or_null(NodePath("DockVendorNPC")) as DockVendorNPC
	if _vendor_npc == null:
		_vendor_npc = DOCK_VENDOR_SCRIPT.new() as DockVendorNPC
		_vendor_npc.name = "DockVendorNPC"
		vendor_anchor.add_child(_vendor_npc)


func _setup_areas() -> void:
	if safe_zone_area == null:
		safe_zone_area = Area3D.new()
		safe_zone_area.name = "SafeZoneArea"
		add_child(safe_zone_area)
	safe_zone_area.collision_layer = 0
	safe_zone_area.collision_mask = 1
	safe_zone_area.monitoring = true
	safe_zone_area.monitorable = false
	var safe_col: CollisionShape3D = safe_zone_area.get_node_or_null(NodePath("CollisionShape3D")) as CollisionShape3D
	if safe_col == null:
		safe_col = CollisionShape3D.new()
		safe_col.name = "CollisionShape3D"
		safe_zone_area.add_child(safe_col)
	var safe_box := BoxShape3D.new()
	safe_box.size = Vector3(14.0, 7.0, 14.0)
	safe_col.shape = safe_box
	safe_col.position = Vector3(0.0, 2.2, 0.5)
	if not safe_zone_area.body_entered.is_connected(_on_safe_zone_entered):
		safe_zone_area.body_entered.connect(_on_safe_zone_entered)
	if not safe_zone_area.body_exited.is_connected(_on_safe_zone_exited):
		safe_zone_area.body_exited.connect(_on_safe_zone_exited)

	if mission_board_area == null:
		mission_board_area = Area3D.new()
		mission_board_area.name = "MissionBoardArea"
		add_child(mission_board_area)
	if not mission_board_area.is_in_group(&"dock_mission_board"):
		mission_board_area.add_to_group(&"dock_mission_board")
	mission_board_area.collision_layer = 1
	mission_board_area.collision_mask = 0
	mission_board_area.monitoring = false
	mission_board_area.monitorable = true
	var mb_col: CollisionShape3D = mission_board_area.get_node_or_null(NodePath("CollisionShape3D")) as CollisionShape3D
	if mb_col == null:
		mb_col = CollisionShape3D.new()
		mb_col.name = "CollisionShape3D"
		mission_board_area.add_child(mb_col)
	var mb_box := BoxShape3D.new()
	mb_box.size = Vector3(2.4, 2.0, 2.2)
	mb_col.shape = mb_box
	mb_col.position = mission_board_anchor.position + Vector3(0.0, 1.0, 0.85)

	if berth_area == null:
		berth_area = Area3D.new()
		berth_area.name = "DockBerthArea"
		add_child(berth_area)
	if not berth_area.is_in_group(&"dock_berth"):
		berth_area.add_to_group(&"dock_berth")
	berth_area.collision_layer = 1
	berth_area.collision_mask = 0
	berth_area.monitoring = false
	berth_area.monitorable = true
	var br_col: CollisionShape3D = berth_area.get_node_or_null(NodePath("CollisionShape3D")) as CollisionShape3D
	if br_col == null:
		br_col = CollisionShape3D.new()
		br_col.name = "CollisionShape3D"
		berth_area.add_child(br_col)
	var br_box := BoxShape3D.new()
	br_box.size = Vector3(5.2, 3.0, 3.0)
	br_col.shape = br_box
	br_col.position = Vector3(0.0, 1.3, DECK_SIZE.z * 0.5 + 0.4)


func sync_pilings_to_seabed(ocean: Ocean) -> void:
	if ocean == null or not is_instance_valid(ocean):
		return
	for piling: MeshInstance3D in _pilings:
		if not is_instance_valid(piling):
			continue
		var world_pos: Vector3 = piling.global_position if is_inside_tree() else (global_position + piling.position)
		var seabed_y: float = ocean.get_seabed_height(world_pos)
		var bottom_y: float = minf(seabed_y - 1.2, -2.5)
		var top_y: float = DECK_TOP_Y
		var total_h: float = maxf(top_y - bottom_y, 3.5)
		var cyl: CylinderMesh = piling.mesh as CylinderMesh
		if cyl != null:
			var unique_cyl: CylinderMesh = cyl.duplicate() as CylinderMesh
			unique_cyl.height = total_h
			piling.mesh = unique_cyl
		piling.position.y = top_y - total_h * 0.5


func get_pilings_bottom_y_world() -> Array[float]:
	var result: Array[float] = []
	for piling: MeshInstance3D in _pilings:
		if not is_instance_valid(piling):
			continue
		var cyl: CylinderMesh = piling.mesh as CylinderMesh
		var h: float = cyl.height if cyl != null else 10.0
		var center_y: float = piling.global_position.y if is_inside_tree() else (global_position.y + piling.position.y)
		result.append(center_y - h * 0.5)
	return result


func is_player_at_dock(target_player: Player = null) -> bool:
	if target_player != null and is_instance_valid(target_player):
		if _bodies_in_safe_zone.has(target_player):
			return true
		if safe_zone_area != null and safe_zone_area.monitoring and safe_zone_area.overlaps_body(target_player):
			return true
		var local_p: Vector3 = to_local(target_player.global_position)
		return absf(local_p.x) <= 7.0 and absf(local_p.z - 0.5) <= 7.0 and local_p.y >= -1.3 and local_p.y <= 5.7
	for body: Node3D in _bodies_in_safe_zone:
		if is_instance_valid(body) and body.is_in_group(&"player"):
			return true
	return false


func is_boat_docked(target_boat: Boat) -> bool:
	if target_boat == null or not is_instance_valid(target_boat):
		return false
	var berth_pos: Vector3 = get_berth_global_transform().origin
	var d_xz: float = Vector2(
		target_boat.global_position.x - berth_pos.x,
		target_boat.global_position.z - berth_pos.z
	).length()
	return d_xz <= berth_max_distance and absf(target_boat.current_forward_speed) <= berth_max_speed


func get_berth_global_transform() -> Transform3D:
	if berth_point != null and is_inside_tree() and berth_point.is_inside_tree():
		return berth_point.global_transform
	return global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 5.4))


func get_disembark_global_position() -> Vector3:
	if disembark_point != null and is_inside_tree() and disembark_point.is_inside_tree():
		return disembark_point.global_position
	return global_position + Vector3(0.0, DECK_TOP_Y + 0.05, 1.5)


func get_calm_zone_vector() -> Vector4:
	return Vector4(global_position.x, global_position.z, calm_zone_inner_radius, calm_zone_outer_radius)


func get_dock_lantern() -> OmniLight3D:
	return _dock_lantern


func _on_safe_zone_entered(body: Node3D) -> void:
	if body == null or not body.is_in_group(&"player"):
		return
	if not _bodies_in_safe_zone.has(body):
		_bodies_in_safe_zone.append(body)


func _on_safe_zone_exited(body: Node3D) -> void:
	if body == null:
		return
	if _bodies_in_safe_zone.has(body):
		_bodies_in_safe_zone.erase(body)
