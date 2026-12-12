class_name OxygenSystem
extends Node
## Controle de oxigênio, recuperação, estado de agonia e afogamento.

signal oxygen_changed(current: float, max_value: float, ratio: float)
signal agony_changed(intensity: float)
signal drowned()
signal respawn_completed()

@export var max_oxygen: float = 100.0
@export var base_drain_rate: float = 5.0
@export var recovery_rate: float = 28.0
@export var agony_threshold_ratio: float = 0.10
@export var agony_drain_multiplier: float = 0.75
@export var tension_drain_bonus: float = 0.35
@export var respawn_delay_seconds: float = 3.0
@export var unlimited_oxygen: bool = false

var current_oxygen: float = 100.0
var is_dead: bool = false
var agony_intensity: float = 0.0

var _respawn_timer: float = 0.0
var _current_drain_rate: float = 0.0
var _external_drain_multiplier: float = 1.0
var _player: Player = null


func _ready() -> void:
	_player = get_parent() as Player
	current_oxygen = max_oxygen
	oxygen_changed.emit(current_oxygen, max_oxygen, get_oxygen_ratio())
	agony_changed.emit(0.0)


func _physics_process(delta: float) -> void:
	if is_dead:
		_respawn_timer = maxf(_respawn_timer - delta, 0.0)
		if _respawn_timer <= 0.0:
			is_dead = false
			current_oxygen = max_oxygen
			agony_intensity = 0.0
			_current_drain_rate = 0.0
			_external_drain_multiplier = 1.0
			if _player != null and _player.has_method(&"respawn_on_boat"):
				_player.call(&"respawn_on_boat")
			oxygen_changed.emit(current_oxygen, max_oxygen, get_oxygen_ratio())
			agony_changed.emit(0.0)
			respawn_completed.emit()
		return

	var submerged: bool = _is_player_submerged()
	var tension: float = 0.0
	if _player != null and _player.tether_cable != null and _player.tether_cable.has_method(&"get_tension_factor"):
		tension = float(_player.tether_cable.call(&"get_tension_factor"))

	if submerged and not unlimited_oxygen:
		var rate: float = base_drain_rate * (1.0 + tension * tension_drain_bonus) * _external_drain_multiplier
		if get_oxygen_ratio() < agony_threshold_ratio:
			rate *= agony_drain_multiplier
		_current_drain_rate = rate
		current_oxygen = maxf(current_oxygen - rate * delta, 0.0)
	else:
		_current_drain_rate = 0.0
		current_oxygen = minf(current_oxygen + recovery_rate * delta, max_oxygen)

	var ratio: float = get_oxygen_ratio()
	var new_agony: float = (
		0.0
		if ratio >= agony_threshold_ratio
		else clampf((agony_threshold_ratio - ratio) / maxf(agony_threshold_ratio, 0.001), 0.0, 1.0)
	)
	if not is_equal_approx(new_agony, agony_intensity):
		agony_intensity = new_agony
		agony_changed.emit(agony_intensity)

	oxygen_changed.emit(current_oxygen, max_oxygen, ratio)

	if current_oxygen <= 0.0:
		is_dead = true
		_respawn_timer = respawn_delay_seconds
		agony_intensity = 1.0
		agony_changed.emit(1.0)
		if _player != null and _player.has_method(&"on_drowned"):
			_player.call(&"on_drowned")
		drowned.emit()


func _is_player_submerged() -> bool:
	if _player == null:
		return false
	if _player.has_method(&"is_head_underwater"):
		return bool(_player.call(&"is_head_underwater"))
	var eye_height: float = _player.camera_rig.swim_eye_height if _player.camera_rig != null else 0.48
	return (
		_player.state_machine != null
		and _player.state_machine.is_swimming()
		and (_player.global_position.y + eye_height) < _player.get_water_height() - 0.03
	)


func get_oxygen_ratio() -> float:
	return clampf(current_oxygen / maxf(max_oxygen, 0.001), 0.0, 1.0)


func get_agony_intensity() -> float:
	return agony_intensity


func is_in_agony() -> bool:
	return get_oxygen_ratio() < agony_threshold_ratio


func get_current_drain_rate() -> float:
	return _current_drain_rate


func set_external_drain_multiplier(mult: float) -> void:
	_external_drain_multiplier = clampf(mult, 0.5, 2.5)


func get_external_drain_multiplier() -> float:
	return _external_drain_multiplier


func get_respawn_time_left() -> float:
	return _respawn_timer


func set_max_oxygen(new_max: float, refill_to_full: bool = false) -> void:
	max_oxygen = clampf(new_max, 20.0, 300.0)
	if refill_to_full:
		current_oxygen = max_oxygen
	else:
		current_oxygen = minf(current_oxygen, max_oxygen)
	oxygen_changed.emit(current_oxygen, max_oxygen, get_oxygen_ratio())


func refill_oxygen() -> void:
	is_dead = false
	_respawn_timer = 0.0
	current_oxygen = max_oxygen
	agony_intensity = 0.0
	agony_changed.emit(0.0)
	oxygen_changed.emit(current_oxygen, max_oxygen, get_oxygen_ratio())


func reset_oxygen() -> void:
	is_dead = false
	_respawn_timer = 0.0
	current_oxygen = max_oxygen
	agony_intensity = 0.0
	_current_drain_rate = 0.0
	_external_drain_multiplier = 1.0
	oxygen_changed.emit(current_oxygen, max_oxygen, get_oxygen_ratio())
	agony_changed.emit(0.0)
