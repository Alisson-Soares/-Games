extends Node
class_name KeyStructureSystem

@export var camera_controller: Node3D

## O alvo da missão NÃO é estrutura-chave por padrão.
## Só entra como estrutura-chave quando habilitado explicitamente.
@export var include_mission_target_as_key_structure: bool = false:
	set(value):
		include_mission_target_as_key_structure = value
		if is_inside_tree():
			refresh_all()

@export_group("Standard Proximity")
@export var standard_render_distance: float = 28.0
@export var standard_audio_distance: float = 22.0
@export var physics_collision_distance: float = 32.0

@export_group("Key Structure Ranges")
@export var key_render_distance: float = 220.0
@export var key_audio_distance: float = 95.0
@export var key_light_range_multiplier: float = 2.0
@export var update_interval: float = 0.15

var _timer: float = 0.0


static func get_default_key_categories() -> Array[KeyStructureTag.Category]:
	return KeyStructureTag.DEFAULT_KEY_CATEGORIES


func _ready() -> void:
	if camera_controller == null:
		camera_controller = get_node_or_null("../CameraRig") as Node3D
	call_deferred("refresh_all")


func _physics_process(delta: float) -> void:
	_timer += delta
	if _timer >= update_interval:
		_timer = 0.0
		refresh_all()


func set_include_mission_target_as_key_structure(enabled: bool) -> void:
	include_mission_target_as_key_structure = enabled


func is_category_active_key_structure(category: KeyStructureTag.Category) -> bool:
	if KeyStructureTag.is_default_key_category(category):
		return true
	if category == KeyStructureTag.Category.MISSION_TARGET:
		return include_mission_target_as_key_structure
	return false


func refresh_all() -> void:
	if not is_inside_tree():
		return
	var ref_pos: Vector3 = _get_reference_position()
	var nodes: Array[Node] = get_tree().get_nodes_in_group(KeyStructureTag.GROUP_NAME)
	for n in nodes:
		if not (n is KeyStructureTag):
			continue
		var tag := n as KeyStructureTag
		var active_as_key: bool = is_category_active_key_structure(tag.category)
		var dist: float = ref_pos.distance_to(tag.get_target_position())
		var render_dist: float = key_render_distance if active_as_key else standard_render_distance
		var audio_dist: float = key_audio_distance if active_as_key else standard_audio_distance
		tag.apply_proximity_state(
			dist,
			active_as_key,
			render_dist,
			audio_dist,
			physics_collision_distance,
			key_light_range_multiplier
		)


func _get_reference_position() -> Vector3:
	if camera_controller != null:
		if camera_controller.has_method("get_camera"):
			var cam: Camera3D = camera_controller.get_camera()
			if cam != null:
				return cam.global_position
		return camera_controller.global_position
	var vp_cam: Camera3D = get_viewport().get_camera_3d()
	if vp_cam != null:
		return vp_cam.global_position
	return Vector3.ZERO
