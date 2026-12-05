extends Node3D
class_name RescueTarget

signal collected()

@export var collect_range: float = 3.2
@export var pulse_speed: float = 2.6

var is_collected: bool = false

var _beacon_light: OmniLight3D
var _time: float = 0.0


func _ready() -> void:
	_beacon_light = get_node_or_null("BeaconLight") as OmniLight3D


func can_collect(from_pos: Vector3) -> bool:
	return not is_collected and global_position.distance_to(from_pos) <= collect_range


func collect() -> void:
	if is_collected:
		return
	is_collected = true
	visible = false
	collected.emit()


func reset_target() -> void:
	is_collected = false
	visible = true


func _process(delta: float) -> void:
	if is_collected or _beacon_light == null:
		return
	_time += delta
	_beacon_light.light_energy = 3.0 + sin(_time * pulse_speed) * 0.8
