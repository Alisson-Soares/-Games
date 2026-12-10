extends MeshInstance3D
class_name Ocean

const GRAVITY: float = 9.8
const TWO_PI: float = 6.28318530718

@export var follow_target: Node3D
@export var boat_mask_target: Node3D
@export var enable_boat_mask: bool = true
@export var base_height: float = 0.0

## xy = direction, z = steepness, w = wavelength (meters)
@export var waves: Array[Vector4] = [
	Vector4(0.9438, 0.3303, 0.16, 34.0),
	Vector4(0.4472, 0.8944, 0.13, 23.0),
	Vector4(-0.6549, 0.7557, 0.10, 16.0),
	Vector4(0.8619, -0.5070, 0.07, 11.0),
	Vector4(-0.3011, -0.9536, 0.05, 8.0),
]

var wave_time: float = 0.0
var _shader_material: ShaderMaterial
var _cell_size: float = 1.25


func _ready() -> void:
	# Run before Boat (0) and CameraRig (10) so wave_time and mesh position match physics queries
	process_physics_priority = -10

	if follow_target == null:
		follow_target = get_node_or_null("../Boat") as Node3D

	if mesh is PlaneMesh:
		var plane: PlaneMesh = mesh as PlaneMesh
		_cell_size = plane.size.x / float(plane.subdivide_width + 1)

	var mat: Material = material_override if material_override != null else get_active_material(0)
	if mat is ShaderMaterial:
		_shader_material = mat as ShaderMaterial

	for i in range(mini(waves.size(), 5)):
		var w: Vector4 = waves[i]
		var dir: Vector2 = Vector2(w.x, w.y)
		if dir.length_squared() > 0.0:
			dir = dir.normalized()
		var normalized_wave := Vector4(dir.x, dir.y, w.z, w.w)
		waves[i] = normalized_wave
		if _shader_material != null:
			_shader_material.set_shader_parameter("wave_%d" % i, normalized_wave)

	if _shader_material != null:
		_shader_material.set_shader_parameter("wave_time", wave_time)
		_update_boat_mask()


func _physics_process(delta: float) -> void:
	wave_time += delta
	if _shader_material != null:
		_shader_material.set_shader_parameter("wave_time", wave_time)
		_update_boat_mask()

	if follow_target != null and _cell_size > 0.0:
		var snapped_x: float = floorf(follow_target.global_position.x / _cell_size) * _cell_size
		var snapped_z: float = floorf(follow_target.global_position.z / _cell_size) * _cell_size
		global_position = Vector3(snapped_x, base_height, snapped_z)


func _process(_delta: float) -> void:
	# Keep hull mask transform current at render framerate as well as physics ticks
	if _shader_material != null:
		_update_boat_mask()


func set_follow_target(new_target: Node3D) -> void:
	follow_target = new_target


func _update_boat_mask() -> void:
	if _shader_material == null:
		return
	if enable_boat_mask and boat_mask_target != null:
		_shader_material.set_shader_parameter("boat_mask_enabled", true)
		_shader_material.set_shader_parameter("boat_inv_transform", boat_mask_target.global_transform.affine_inverse())
	else:
		_shader_material.set_shader_parameter("boat_mask_enabled", false)


func _evaluate_gerstner_with_velocity(world_x: float, world_z: float, t: float) -> Vector4:
	var disp_x: float = 0.0
	var disp_y: float = 0.0
	var disp_z: float = 0.0
	var vel_y: float = 0.0
	var count: int = mini(waves.size(), 5)
	for i in range(count):
		var w: Vector4 = waves[i]
		var d := Vector2(w.x, w.y).normalized()
		var steepness: float = w.z
		var wavelength: float = maxf(w.w, 0.001)
		var k: float = TWO_PI / wavelength
		var c: float = sqrt(GRAVITY / k)
		var f: float = k * (d.x * world_x + d.y * world_z - c * t)
		var a: float = steepness / k
		var cos_f: float = cos(f)
		var sin_f: float = sin(f)
		disp_x += d.x * (a * cos_f)
		disp_y += a * sin_f
		disp_z += d.y * (a * cos_f)
		vel_y += -steepness * c * cos_f
	return Vector4(disp_x, disp_y, disp_z, vel_y)


func get_wave_displacement(world_x: float, world_z: float, t: float = wave_time) -> Vector3:
	var res: Vector4 = _evaluate_gerstner_with_velocity(world_x, world_z, t)
	return Vector3(res.x, res.y, res.z)


func get_wave_state(world_x: float, world_z: float, t: float = wave_time) -> Vector2:
	# Invert horizontal Gerstner displacement via fixed-point iteration so queries match displaced surface
	var x0: float = world_x
	var z0: float = world_z
	var res := Vector4.ZERO
	for _iter in range(4):
		res = _evaluate_gerstner_with_velocity(x0, z0, t)
		x0 = world_x - res.x
		z0 = world_z - res.z
	res = _evaluate_gerstner_with_velocity(x0, z0, t)
	return Vector2(base_height + res.y, res.w)


func get_wave_height(world_x: float, world_z: float, t: float = wave_time) -> float:
	return get_wave_state(world_x, world_z, t).x
