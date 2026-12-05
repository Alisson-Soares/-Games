extends Node
class_name KeyStructureTag

const GROUP_NAME: StringName = &"key_structure_tags"

enum Category {
	CITY_LIGHT,     # Luzes das cidades
	LOCATOR_BUOY,   # Boias de localização
	LIGHTHOUSE,     # Faróis
	OTHER_BOAT,     # Outros barcos
	SUN,            # O sol
	MISSION_TARGET, # Alvo da missão (não é estrutura-chave por padrão; requer opt-in explícito)
}

const DEFAULT_KEY_CATEGORIES: Array[Category] = [
	Category.CITY_LIGHT,
	Category.LOCATOR_BUOY,
	Category.LIGHTHOUSE,
	Category.OTHER_BOAT,
	Category.SUN,
]

@export var category: Category = Category.LOCATOR_BUOY

@export_group("Optional Overrides (0 = use system default)")
@export var custom_render_distance: float = 0.0
@export var custom_audio_distance: float = 0.0
@export var custom_collision_distance: float = 0.0

var is_active_key_structure: bool = false
var is_rendered: bool = true
var is_collision_active: bool = true
var last_distance: float = 0.0

var _target_node: Node3D
var _visuals: Array[GeometryInstance3D] = []
var _lights: Array[Light3D] = []
var _base_light_ranges: Dictionary = {}
var _audio_players: Array[AudioStreamPlayer3D] = []
var _collision_shapes: Array[Node] = []


static func is_default_key_category(cat: Category) -> bool:
	return cat in DEFAULT_KEY_CATEGORIES


func _ready() -> void:
	add_to_group(GROUP_NAME)
	_target_node = get_parent() as Node3D
	_cache_descendants(_target_node)


func _cache_descendants(root: Node) -> void:
	_visuals.clear()
	_lights.clear()
	_base_light_ranges.clear()
	_audio_players.clear()
	_collision_shapes.clear()
	if root == null:
		return
	_collect_recursive(root)


func _collect_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		_visuals.append(node as GeometryInstance3D)
	if node is Light3D:
		var light := node as Light3D
		_lights.append(light)
		if light is OmniLight3D:
			_base_light_ranges[light] = (light as OmniLight3D).omni_range
		elif light is SpotLight3D:
			_base_light_ranges[light] = (light as SpotLight3D).spot_range
	if node is AudioStreamPlayer3D:
		_audio_players.append(node as AudioStreamPlayer3D)
	if node is CollisionShape3D or node is CollisionPolygon3D:
		_collision_shapes.append(node)

	for child in node.get_children():
		if child == self:
			continue
		_collect_recursive(child)


func get_target_position() -> Vector3:
	return _target_node.global_position if _target_node != null else Vector3.ZERO


func apply_proximity_state(
	distance: float,
	active_as_key: bool,
	render_dist: float,
	audio_dist: float,
	collision_dist: float,
	light_range_mult: float
) -> void:
	last_distance = distance
	is_active_key_structure = active_as_key

	if category == Category.SUN:
		is_rendered = true
		is_collision_active = false
		return

	var collected: bool = _target_node != null and _target_node.get("is_collected") == true
	var eff_render_dist: float = custom_render_distance if custom_render_distance > 0.0 else render_dist
	var eff_audio_dist: float = custom_audio_distance if custom_audio_distance > 0.0 else audio_dist
	var eff_collision_dist: float = custom_collision_distance if custom_collision_distance > 0.0 else collision_dist

	var should_render: bool = (not collected) and (distance <= eff_render_dist)
	is_rendered = should_render

	for vis in _visuals:
		if is_instance_valid(vis):
			vis.visible = should_render
			vis.visibility_range_end = eff_render_dist

	var mult: float = light_range_mult if active_as_key else 1.0
	for light in _lights:
		if not is_instance_valid(light) or light is DirectionalLight3D:
			continue
		light.visible = should_render
		light.distance_fade_enabled = true
		light.distance_fade_begin = eff_render_dist * 0.75
		light.distance_fade_length = maxf(eff_render_dist * 0.25, 2.0)
		if light is OmniLight3D:
			(light as OmniLight3D).omni_range = float(_base_light_ranges.get(light, 14.0)) * mult
		elif light is SpotLight3D:
			(light as SpotLight3D).spot_range = float(_base_light_ranges.get(light, 14.0)) * mult

	for audio in _audio_players:
		if is_instance_valid(audio):
			audio.max_distance = eff_audio_dist

	var should_collide: bool = (not collected) and (distance <= eff_collision_dist)
	is_collision_active = should_collide
	for shape in _collision_shapes:
		if is_instance_valid(shape):
			shape.set("disabled", not should_collide)
