class_name MarineAmbient
extends Node3D
## Coordenador da vida marinha, partículas submersas e gancho de ocultação/fuga por psicose.

signal marine_life_visibility_changed(hidden: bool)
signal bioluminescent_school_fled(world_pos: Vector3, role: int)

@onready var marine_snow: MarineSnow = get_node_or_null(NodePath("MarineSnow")) as MarineSnow
@onready var common_schools: CommonSchools = get_node_or_null(NodePath("CommonSchools")) as CommonSchools
@onready var bioluminescent_school: BioluminescentSchool = get_node_or_null(NodePath("BioluminescentSchool")) as BioluminescentSchool

var is_marine_life_hidden: bool = false
var _vanish_timer: float = 0.0


func _ready() -> void:
	_connect_school_signals()


func _process(delta: float) -> void:
	if _vanish_timer > 0.0:
		_vanish_timer = maxf(_vanish_timer - delta, 0.0)
		if _vanish_timer <= 0.0 and is_marine_life_hidden:
			set_psychosis_vanish(false, 0.0)


func bind_systems(target_ocean: Ocean, target_player: Node3D = null, target_boat: Node3D = null) -> void:
	_connect_school_signals()
	if common_schools != null and is_instance_valid(common_schools):
		common_schools.bind_ocean(target_ocean, target_player)
	if bioluminescent_school != null and is_instance_valid(bioluminescent_school):
		bioluminescent_school.bind_systems(target_ocean, target_player, target_boat)


func set_psychosis_vanish(hidden: bool, duration_seconds: float = 0.0) -> void:
	var changed: bool = is_marine_life_hidden != hidden
	is_marine_life_hidden = hidden
	_vanish_timer = maxf(duration_seconds, 0.0) if hidden else 0.0

	if common_schools != null and is_instance_valid(common_schools):
		common_schools.set_suppressed(hidden)
	if bioluminescent_school != null and is_instance_valid(bioluminescent_school):
		bioluminescent_school.set_suppressed(hidden)

	if changed:
		marine_life_visibility_changed.emit(hidden)


func set_marine_life_suppressed(suppressed: bool, duration_seconds: float = 0.0) -> void:
	set_psychosis_vanish(suppressed, duration_seconds)


func trigger_school_flee(origin: Vector3, include_bio: bool = true) -> void:
	if common_schools != null and is_instance_valid(common_schools):
		common_schools.flee_from_point(origin)
	if include_bio and bioluminescent_school != null and is_instance_valid(bioluminescent_school):
		bioluminescent_school.trigger_flee(origin)


func reposition_near_wrecks(wreck_positions: Array[Vector3]) -> void:
	if common_schools != null and is_instance_valid(common_schools):
		common_schools.reposition_near_wrecks(wreck_positions)
	if bioluminescent_school != null and is_instance_valid(bioluminescent_school):
		bioluminescent_school.reposition_near_wrecks(wreck_positions)


func set_bioluminescent_role(role: BioluminescentSchool.SchoolRole) -> void:
	if bioluminescent_school != null and is_instance_valid(bioluminescent_school):
		bioluminescent_school.set_role(role)


func reset_ambient() -> void:
	set_psychosis_vanish(false, 0.0)
	if common_schools != null and is_instance_valid(common_schools):
		common_schools.reset_school()
	if bioluminescent_school != null and is_instance_valid(bioluminescent_school):
		bioluminescent_school.reset_school()


func is_any_school_active() -> bool:
	var c_act: bool = common_schools != null and is_instance_valid(common_schools) and common_schools.is_active()
	var b_act: bool = bioluminescent_school != null and is_instance_valid(bioluminescent_school) and bioluminescent_school.is_glowing_active()
	return c_act or b_act


func is_marine_life_suppressed() -> bool:
	return is_marine_life_hidden


func get_bioluminescent_role_name() -> String:
	if bioluminescent_school != null and is_instance_valid(bioluminescent_school):
		return bioluminescent_school.get_role_name()
	return "NONE"


func get_bioluminescent_world_position() -> Vector3:
	if bioluminescent_school != null and is_instance_valid(bioluminescent_school):
		return bioluminescent_school.get_school_world_position()
	return Vector3.ZERO


func is_bioluminescent_audible() -> bool:
	return bioluminescent_school != null and is_instance_valid(bioluminescent_school) and bioluminescent_school.is_glowing_active()


func _connect_school_signals() -> void:
	if bioluminescent_school != null and is_instance_valid(bioluminescent_school):
		if not bioluminescent_school.school_fled_suddenly.is_connected(_on_bio_school_fled):
			bioluminescent_school.school_fled_suddenly.connect(_on_bio_school_fled)


func _on_bio_school_fled(world_pos: Vector3, role: BioluminescentSchool.SchoolRole) -> void:
	bioluminescent_school_fled.emit(world_pos, int(role))
