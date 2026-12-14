class_name SireneLight
extends Node3D
## Controlador dedicado de giro contínuo em 360° e pulsação luminosa da sirene do barco.

@export var enabled: bool = true:
	set(value):
		enabled = value
		_apply_state()

@export var rotation_speed_rad: float = 4.2
@export var pulse_speed: float = 5.5
@export var omni_min_energy: float = 0.9
@export var omni_max_energy: float = 2.4

@onready var omni_light: OmniLight3D = get_node_or_null(NodePath("SireneOmni")) as OmniLight3D
@onready var beacon_spot: SpotLight3D = get_node_or_null(NodePath("SireneBeaconSpot")) as SpotLight3D

var _spin_angle: float = 0.0
var _pulse_phase: float = 0.0
var _dome_material: BaseMaterial3D = null


func _ready() -> void:
	_apply_state()


func set_dome_material(mat: BaseMaterial3D) -> void:
	_dome_material = mat
	_apply_state()


func set_enabled(value: bool) -> void:
	enabled = value


func _process(delta: float) -> void:
	if not enabled:
		return

	_spin_angle = wrapf(_spin_angle + rotation_speed_rad * delta, 0.0, TAU)
	_pulse_phase = wrapf(_pulse_phase + pulse_speed * delta, 0.0, TAU)

	if beacon_spot != null:
		beacon_spot.transform = Transform3D(Basis(Vector3.UP, _spin_angle), Vector3.ZERO)

	var pulse: float = 0.5 + 0.5 * sin(_pulse_phase)
	if omni_light != null:
		omni_light.light_energy = lerpf(omni_min_energy, omni_max_energy, pulse)
	if _dome_material != null:
		_dome_material.emission_energy_multiplier = lerpf(1.2, 3.2, pulse)


func _apply_state() -> void:
	visible = enabled
	if omni_light != null:
		omni_light.visible = enabled
		if not enabled:
			omni_light.light_energy = 0.0
	if beacon_spot != null:
		beacon_spot.visible = enabled
		if enabled:
			beacon_spot.transform = Transform3D(Basis(Vector3.UP, _spin_angle), Vector3.ZERO)
	if _dome_material != null:
		_dome_material.emission_enabled = enabled
		_dome_material.emission = Color(1.0, 0.28, 0.06, 1.0)
		if not enabled:
			_dome_material.emission_energy_multiplier = 0.0
		else:
			var pulse: float = 0.5 + 0.5 * sin(_pulse_phase)
			_dome_material.emission_energy_multiplier = lerpf(1.2, 3.2, pulse)
