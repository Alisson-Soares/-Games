class_name Island
extends Node3D
## Dados espaciais, raio de costa, altura e tipo de transição da ilha costeira.

@export var island_id: int = 0
@export var coast_radius: float = 20.0
@export var depth_influence_radius: float = 50.0
@export var peak_height: float = 14.0
@export var transition_type: StringName = &"continuous"
@export var is_inhabited: bool = false


func configure_from_data(data: Dictionary) -> void:
	island_id = int(data.get("id", 0))
	name = "Island_%02d" % island_id
	position = data.get("position", Vector3.ZERO) as Vector3
	coast_radius = float(data.get("coast_radius", 20.0))
	depth_influence_radius = float(data.get("depth_influence_radius", 50.0))
	peak_height = float(data.get("peak_height", 14.0))
	transition_type = StringName(str(data.get("transition_type", "continuous")))
	is_inhabited = bool(data.get("is_inhabited", island_id == 0))
