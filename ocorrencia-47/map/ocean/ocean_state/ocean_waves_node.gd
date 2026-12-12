class_name OceanWavesNode
extends Node
## Cálculo matemático das ondas Gerstner sincronizado entre CPU (GDScript) e GPU (Shader).

@export var ocean_mesh_path: NodePath = NodePath("../../OceanMesh")
@export var wave_speed_scale: float = 1.0
@export var wave_amplitude_scale: float = 1.0

@export var wave_1: Vector4 = Vector4(1.0, 0.35, 0.16, 26.0)
@export var wave_2: Vector4 = Vector4(0.3, 0.95, 0.13, 17.0)
@export var wave_3: Vector4 = Vector4(-0.65, 0.75, 0.10, 11.0)
@export var wave_4: Vector4 = Vector4(0.85, -0.5, 0.08, 6.5)

var wave_time: float = 0.0
var _shader_material: ShaderMaterial = null


func _ready() -> void:
	_shader_material = _get_ocean_material()
	sync_shader_parameters()


func _physics_process(delta: float) -> void:
	wave_time += delta
	if _shader_material != null:
		_shader_material.set_shader_parameter(&"wave_time", wave_time)


func sync_shader_parameters() -> void:
	if _shader_material == null:
		_shader_material = _get_ocean_material()
	if _shader_material == null:
		return
	_shader_material.set_shader_parameter(&"wave_time", wave_time)
	_shader_material.set_shader_parameter(&"wave_speed_scale", wave_speed_scale)
	_shader_material.set_shader_parameter(&"wave_amplitude_scale", wave_amplitude_scale)
	_shader_material.set_shader_parameter(&"wave_1", wave_1)
	_shader_material.set_shader_parameter(&"wave_2", wave_2)
	_shader_material.set_shader_parameter(&"wave_3", wave_3)
	_shader_material.set_shader_parameter(&"wave_4", wave_4)


func get_wave_displacement_at_rest(rest_xz: Vector2, at_time: float = -1.0) -> Vector3:
	var t: float = wave_time if at_time < 0.0 else at_time
	var disp: Vector3 = _gerstner_offset(wave_1, rest_xz, t)
	disp += _gerstner_offset(wave_2, rest_xz, t)
	disp += _gerstner_offset(wave_3, rest_xz, t)
	disp += _gerstner_offset(wave_4, rest_xz, t)
	return disp


func get_wave_displacement(world_position: Vector3, at_time: float = -1.0) -> Vector3:
	var target_xz := Vector2(world_position.x, world_position.z)
	var sample_xz: Vector2 = target_xz
	var disp: Vector3 = Vector3.ZERO
	for _i in range(2):
		disp = get_wave_displacement_at_rest(sample_xz, at_time)
		sample_xz = target_xz - Vector2(disp.x, disp.z)
	return get_wave_displacement_at_rest(sample_xz, at_time)


func get_wave_height(world_position: Vector3, base_y: float = 0.0, at_time: float = -1.0) -> float:
	return base_y + get_wave_displacement(world_position, at_time).y


func get_wave_normal(world_position: Vector3, sample_step: float = 0.35, at_time: float = -1.0) -> Vector3:
	var step: float = maxf(sample_step, 0.05)
	var h_left: float = get_wave_height(world_position + Vector3(-step, 0.0, 0.0), 0.0, at_time)
	var h_right: float = get_wave_height(world_position + Vector3(step, 0.0, 0.0), 0.0, at_time)
	var h_back: float = get_wave_height(world_position + Vector3(0.0, 0.0, -step), 0.0, at_time)
	var h_front: float = get_wave_height(world_position + Vector3(0.0, 0.0, step), 0.0, at_time)
	var tangent_x := Vector3(2.0 * step, h_right - h_left, 0.0)
	var tangent_z := Vector3(0.0, h_front - h_back, 2.0 * step)
	return tangent_z.cross(tangent_x).normalized()


func _gerstner_offset(wave: Vector4, xz: Vector2, t: float) -> Vector3:
	var k: float = TAU / maxf(wave.w, 0.001)
	var c: float = sqrt(9.8 / k) * wave_speed_scale
	var dir := Vector2(wave.x, wave.y)
	var dir_len: float = dir.length()
	if dir_len <= 0.0001:
		return Vector3.ZERO
	dir /= dir_len
	var f: float = k * (dir.dot(xz) - c * t)
	var a: float = (wave.z / k) * wave_amplitude_scale
	return Vector3(dir.x * a * cos(f), a * sin(f), dir.y * a * cos(f))


func _get_ocean_material() -> ShaderMaterial:
	var mesh_instance: MeshInstance3D = get_node_or_null(ocean_mesh_path) as MeshInstance3D
	if mesh_instance == null:
		return null
	if mesh_instance.material_override is ShaderMaterial:
		return mesh_instance.material_override as ShaderMaterial
	var override_mat: Material = mesh_instance.get_surface_override_material(0)
	if override_mat is ShaderMaterial:
		return override_mat as ShaderMaterial
	if mesh_instance.mesh != null:
		var surface_mat: Material = mesh_instance.mesh.surface_get_material(0)
		if surface_mat is ShaderMaterial:
			return surface_mat as ShaderMaterial
	return null
