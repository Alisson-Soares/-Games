extends Node
class_name OxygenSystem

signal oxygen_changed(current: float, maximum: float, ratio: float)
signal oxygen_depleted()

@export var diver: Node3D
@export var tether_cable: Node3D

@export_group("Oxygen Rates")
@export var max_oxygen: float = 100.0
@export var drain_rate_submerged: float = 4.2
@export var extra_drain_when_stretched: float = 4.8
@export var recover_rate_surface: float = 28.0
@export var low_oxygen_threshold: float = 30.0
@export_range(0.35, 0.85, 0.05) var emergency_oxygen_scale: float = 0.55

var current_oxygen: float = 100.0
var is_depleted: bool = false
var is_draining: bool = false
var active_tension_ratio: float = 0.0
var in_emergency: bool = false
var enabled: bool = true


func _ready() -> void:
	# Run after Ocean (-10), TetherCable (-5), Boat/Diver (0), and before CameraRig (10)
	process_physics_priority = 5

	if diver == null:
		diver = get_node_or_null("../Diver") as Node3D
	if tether_cable == null:
		tether_cable = get_node_or_null("../TetherCable") as Node3D

	var settings: Node = get_node_or_null("/root/GameSettings")
	if settings != null:
		if settings.has_method("get_max_oxygen"):
			max_oxygen = maxf(float(settings.get_max_oxygen()), 10.0)
		if settings.has_signal("debug_settings_changed") and not settings.debug_settings_changed.is_connected(_on_debug_settings_changed):
			settings.debug_settings_changed.connect(_on_debug_settings_changed)
		if settings.has_signal("oxygen_add_requested") and not settings.oxygen_add_requested.is_connected(add_oxygen):
			settings.oxygen_add_requested.connect(add_oxygen)
		if settings.has_signal("oxygen_refill_requested") and not settings.oxygen_refill_requested.is_connected(refill_oxygen):
			settings.oxygen_refill_requested.connect(refill_oxygen)

	reset_oxygen()


func get_oxygen_ratio() -> float:
	return clampf(current_oxygen / maxf(max_oxygen, 0.01), 0.0, 1.0)


func reset_oxygen() -> void:
	current_oxygen = max_oxygen
	is_depleted = false
	is_draining = false
	active_tension_ratio = 0.0
	in_emergency = false
	enabled = true
	oxygen_changed.emit(current_oxygen, max_oxygen, get_oxygen_ratio())


func apply_emergency_pressure(scale_factor: float = -1.0) -> void:
	in_emergency = true
	var factor: float = emergency_oxygen_scale if scale_factor <= 0.0 else scale_factor
	var reduced: float = current_oxygen * factor
	current_oxygen = clampf(maxf(reduced, minf(current_oxygen, 8.0)), 0.0, max_oxygen)
	is_depleted = current_oxygen <= 0.0
	oxygen_changed.emit(current_oxygen, max_oxygen, get_oxygen_ratio())


func apply_max_oxygen(new_max: float, refill_difference: bool = true) -> void:
	var old_max: float = max_oxygen
	max_oxygen = maxf(new_max, 10.0)
	if refill_difference and max_oxygen > old_max:
		current_oxygen += max_oxygen - old_max
	current_oxygen = clampf(current_oxygen, 0.0, max_oxygen)
	is_depleted = current_oxygen <= 0.0
	oxygen_changed.emit(current_oxygen, max_oxygen, get_oxygen_ratio())


func add_oxygen(amount: float) -> void:
	current_oxygen = clampf(current_oxygen + amount, 0.0, max_oxygen)
	if current_oxygen > 0.0:
		is_depleted = false
	oxygen_changed.emit(current_oxygen, max_oxygen, get_oxygen_ratio())


func refill_oxygen() -> void:
	current_oxygen = max_oxygen
	is_depleted = false
	oxygen_changed.emit(current_oxygen, max_oxygen, get_oxygen_ratio())


func _on_debug_settings_changed() -> void:
	var settings: Node = get_node_or_null("/root/GameSettings")
	if settings != null and settings.has_method("get_max_oxygen"):
		apply_max_oxygen(float(settings.get_max_oxygen()), true)


func _physics_process(delta: float) -> void:
	if not enabled or is_depleted:
		return

	var submerged: bool = diver != null and diver.get("is_active") == true and diver.get("is_submerged") == true
	is_draining = submerged

	if submerged:
		if tether_cable != null and tether_cable.get("is_active") == true:
			active_tension_ratio = clampf(float(tether_cable.get("tension_ratio")), 0.0, 1.0)
		else:
			active_tension_ratio = 0.0

		var drain: float = drain_rate_submerged + extra_drain_when_stretched * active_tension_ratio
		current_oxygen = maxf(0.0, current_oxygen - drain * delta)
		oxygen_changed.emit(current_oxygen, max_oxygen, get_oxygen_ratio())

		if current_oxygen <= 0.0:
			is_depleted = true
			oxygen_depleted.emit()
	else:
		active_tension_ratio = 0.0
		if current_oxygen < max_oxygen:
			current_oxygen = minf(max_oxygen, current_oxygen + recover_rate_surface * delta)
			oxygen_changed.emit(current_oxygen, max_oxygen, get_oxygen_ratio())
