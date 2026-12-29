class_name DockVendorNPC
extends Node3D
## NPC vendedor fixo do cais (placeholder low poly sem cutscene nem diálogo longo).

@export var interact_box_size: Vector3 = Vector3(2.2, 2.0, 2.2)

var _body_pivot: Node3D = null
var _interact_area: Area3D = null
var _idle_phase: float = 0.0


func _ready() -> void:
	_build_placeholder_visual()
	_setup_interact_area()


func _process(delta: float) -> void:
	if _body_pivot == null:
		return
	_idle_phase = wrapf(_idle_phase + delta * 1.4, 0.0, TAU)
	_body_pivot.position.y = sin(_idle_phase) * 0.015


func get_interact_area() -> Area3D:
	return _interact_area


func _build_placeholder_visual() -> void:
	if get_node_or_null(NodePath("BodyPivot")) != null:
		_body_pivot = get_node_or_null(NodePath("BodyPivot")) as Node3D
		return

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	add_child(_body_pivot)

	var coat_mat := StandardMaterial3D.new()
	coat_mat.albedo_color = Color(0.58, 0.42, 0.16, 1.0)
	coat_mat.roughness = 0.86

	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.68, 0.54, 0.44, 1.0)
	skin_mat.roughness = 0.88

	var hat_mat := StandardMaterial3D.new()
	hat_mat.albedo_color = Color(0.18, 0.22, 0.26, 1.0)
	hat_mat.roughness = 0.82

	var pants_mat := StandardMaterial3D.new()
	pants_mat.albedo_color = Color(0.16, 0.19, 0.22, 1.0)
	pants_mat.roughness = 0.90

	var legs := MeshInstance3D.new()
	legs.name = "Legs"
	var legs_box := BoxMesh.new()
	legs_box.size = Vector3(0.36, 0.72, 0.24)
	legs.mesh = legs_box
	legs.position = Vector3(0.0, 0.36, 0.0)
	legs.material_override = pants_mat
	_body_pivot.add_child(legs)

	var torso := MeshInstance3D.new()
	torso.name = "Torso"
	var torso_box := BoxMesh.new()
	torso_box.size = Vector3(0.46, 0.68, 0.28)
	torso.mesh = torso_box
	torso.position = Vector3(0.0, 1.05, 0.0)
	torso.material_override = coat_mat
	_body_pivot.add_child(torso)

	var head := MeshInstance3D.new()
	head.name = "Head"
	var head_box := BoxMesh.new()
	head_box.size = Vector3(0.28, 0.28, 0.26)
	head.mesh = head_box
	head.position = Vector3(0.0, 1.54, 0.0)
	head.material_override = skin_mat
	_body_pivot.add_child(head)

	var hat := MeshInstance3D.new()
	hat.name = "Hat"
	var hat_cyl := CylinderMesh.new()
	hat_cyl.top_radius = 0.17
	hat_cyl.bottom_radius = 0.20
	hat_cyl.height = 0.12
	hat_cyl.radial_segments = 8
	hat.mesh = hat_cyl
	hat.position = Vector3(0.0, 1.72, 0.0)
	hat.material_override = hat_mat
	_body_pivot.add_child(hat)


func _setup_interact_area() -> void:
	_interact_area = get_node_or_null(NodePath("VendorInteractArea")) as Area3D
	if _interact_area == null:
		_interact_area = Area3D.new()
		_interact_area.name = "VendorInteractArea"
		add_child(_interact_area)
	if not _interact_area.is_in_group(&"dock_vendor"):
		_interact_area.add_to_group(&"dock_vendor")
	_interact_area.collision_layer = 1
	_interact_area.collision_mask = 0
	_interact_area.monitoring = false
	_interact_area.monitorable = true

	var col: CollisionShape3D = _interact_area.get_node_or_null(NodePath("CollisionShape3D")) as CollisionShape3D
	if col == null:
		col = CollisionShape3D.new()
		col.name = "CollisionShape3D"
		_interact_area.add_child(col)
	var box := BoxShape3D.new()
	box.size = interact_box_size
	col.shape = box
	col.position = Vector3(0.0, 1.0, 0.85)
