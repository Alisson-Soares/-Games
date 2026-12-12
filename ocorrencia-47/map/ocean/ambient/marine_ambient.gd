class_name MarineAmbient
extends Node3D
## Coordenador da vida marinha, partículas submersas e gancho de ocultação por psicose.

signal marine_life_visibility_changed(hidden: bool)

var is_marine_life_hidden: bool = false
var _vanish_timer: float = 0.0


func _process(delta: float) -> void:
	if _vanish_timer > 0.0:
		_vanish_timer = maxf(_vanish_timer - delta, 0.0)
		if _vanish_timer <= 0.0 and is_marine_life_hidden:
			set_psychosis_vanish(false, 0.0)


func set_psychosis_vanish(hidden: bool, duration_seconds: float = 0.0) -> void:
	var changed: bool = is_marine_life_hidden != hidden
	is_marine_life_hidden = hidden
	_vanish_timer = maxf(duration_seconds, 0.0) if hidden else 0.0

	for child: Node in get_children():
		if child is Node3D and child.name != &"MarineSnow":
			(child as Node3D).visible = not hidden

	if changed:
		marine_life_visibility_changed.emit(hidden)
