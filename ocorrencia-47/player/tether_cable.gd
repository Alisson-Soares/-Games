class_name TetherCable
extends Node3D
## Física elástica, limite máximo e visualização da corda de resgate.

@export var is_linked: bool = false
@export var max_length: float = 25.0
@export var slack_length: float = 18.0
@export var elastic_stiffness: float = 6.0

var _mesh_instance: MeshInstance3D = null
var _immediate_mesh: ImmediateMesh = null


func _ready() -> void:
	_immediate_mesh = ImmediateMesh.new()
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.mesh = _immediate_mesh
	_mesh_instance.top_level = true
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.82, 0.65, 0.28, 1.0)
	_mesh_instance.material_override = mat
	add_child(_mesh_instance)
	_mesh_instance.visible = is_linked


func set_linked(linked: bool) -> void:
	is_linked = linked
	if _mesh_instance != null:
		_mesh_instance.visible = linked
	if not linked and _immediate_mesh != null:
		_immediate_mesh.clear_surfaces()


func apply_tether_constraint(
	player_position: Vector3,
	anchor_position: Vector3,
	desired_velocity: Vector3,
	delta: float
) -> Vector3:
	if not is_linked:
		return desired_velocity

	var to_player: Vector3 = player_position - anchor_position
	var dist: float = to_player.length()
	if dist <= slack_length or dist <= 0.001:
		return desired_velocity

	var radial_dir: Vector3 = to_player / dist
	var out_speed: float = desired_velocity.dot(radial_dir)
	var result_vel: Vector3 = desired_velocity

	if dist >= max_length:
		if out_speed > 0.0:
			result_vel -= radial_dir * out_speed
		var overshoot: float = dist - max_length
		result_vel -= radial_dir * (overshoot * elastic_stiffness * maxf(delta * 60.0, 1.0))
	else:
		var stretch_ratio: float = (dist - slack_length) / maxf(max_length - slack_length, 0.1)
		if out_speed > 0.0:
			result_vel -= radial_dir * (out_speed * stretch_ratio * 0.75)

	return result_vel


func update_visual(anchor_position: Vector3, player_attach_position: Vector3) -> void:
	if _immediate_mesh == null or _mesh_instance == null:
		return
	_mesh_instance.visible = is_linked
	_immediate_mesh.clear_surfaces()
	if not is_linked:
		return

	_immediate_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	_immediate_mesh.surface_add_vertex(anchor_position)
	_immediate_mesh.surface_add_vertex(player_attach_position)
	_immediate_mesh.surface_end()
