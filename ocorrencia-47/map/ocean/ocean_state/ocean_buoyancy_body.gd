class_name OceanBuoyancyBody
extends Node
## Componente reutilizável para RigidBody3D: afunda levemente ao entrar na água, desacelera e assenta na superfície.

@export var float_depth: float = 0.25
@export var buoyancy_strength: float = 16.0
@export var linear_drag: float = 2.8
@export var angular_drag: float = 3.2

var _body: RigidBody3D = null
var _ocean: Ocean = null


func _ready() -> void:
	_body = get_parent() as RigidBody3D
	_ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean


func _physics_process(delta: float) -> void:
	if _body == null:
		return
	if _ocean == null or not is_instance_valid(_ocean):
		_ocean = get_tree().get_first_node_in_group(&"ocean") as Ocean
	if _ocean == null:
		return
	_ocean.apply_water_buoyancy_to_body(
		_body,
		delta,
		float_depth,
		buoyancy_strength,
		linear_drag,
		angular_drag
	)
