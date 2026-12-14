class_name MarineSnow
extends Node3D
## Partículas leves em suspensão visíveis exclusivamente dentro do volume iluminado por WaterLightInfluence.

const SNOW_SHADER: Shader = preload("res://map/ocean/ambient/marine_snow.gdshader")

@export_range(64, 1024, 16) var particle_count: int = 360
@export var volume_size: Vector3 = Vector3(28.0, 16.0, 28.0)
@export_range(0.01, 0.25, 0.005) var particle_base_size: float = 0.055
@export_range(0.1, 4.0, 0.05) var particle_brightness: float = 1.25
@export var seed_offset: int = 4701

var _multimesh_instance: MultiMeshInstance3D = null
var _shader_material: ShaderMaterial = null


func _ready() -> void:
	_setup_multimesh()


func sync_water_lights(
	count: int,
	pos_range: PackedVector4Array,
	dir_type: PackedVector4Array,
	refract_depth: PackedVector4Array,
	angles_curve: PackedVector4Array,
	color_energy: PackedVector4Array,
	entry_radius: PackedVector4Array,
	water_level_y: float,
	underwater_blend: float
) -> void:
	if _multimesh_instance == null or _shader_material == null:
		return

	var should_render: bool = is_visible_in_tree() and underwater_blend > 0.01 and count > 0
	_multimesh_instance.visible = should_render
	if not should_render:
		return

	_shader_material.set_shader_parameter(&"water_light_count", count)
	_shader_material.set_shader_parameter(&"water_light_pos_range", pos_range)
	_shader_material.set_shader_parameter(&"water_light_dir_type", dir_type)
	_shader_material.set_shader_parameter(&"water_light_refract_depth", refract_depth)
	_shader_material.set_shader_parameter(&"water_light_angles_curve", angles_curve)
	_shader_material.set_shader_parameter(&"water_light_color_energy", color_energy)
	_shader_material.set_shader_parameter(&"water_light_entry_radius", entry_radius)
	_shader_material.set_shader_parameter(&"water_level_y", water_level_y)
	_shader_material.set_shader_parameter(&"camera_underwater_blend", underwater_blend)
	_shader_material.set_shader_parameter(&"volume_size", volume_size)
	_shader_material.set_shader_parameter(&"particle_base_size", particle_base_size)
	_shader_material.set_shader_parameter(&"particle_brightness", particle_brightness)


func _setup_multimesh() -> void:
	if _multimesh_instance != null and is_instance_valid(_multimesh_instance):
		return

	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = particle_count

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_offset

	var half_vol: Vector3 = volume_size * 0.5
	for i: int in range(particle_count):
		var pos := Vector3(
			rng.randf_range(-half_vol.x, half_vol.x),
			rng.randf_range(-half_vol.y, half_vol.y),
			rng.randf_range(-half_vol.z, half_vol.z)
		)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos))
		mm.set_instance_custom_data(
			i,
			Color(
				rng.randf(),
				rng.randf(),
				rng.randf(),
				rng.randf()
			)
		)

	_shader_material = ShaderMaterial.new()
	_shader_material.shader = SNOW_SHADER
	_shader_material.set_shader_parameter(&"volume_size", volume_size)
	_shader_material.set_shader_parameter(&"particle_base_size", particle_base_size)
	_shader_material.set_shader_parameter(&"particle_brightness", particle_brightness)

	_multimesh_instance = MultiMeshInstance3D.new()
	_multimesh_instance.name = "IlluminatedParticles"
	_multimesh_instance.top_level = true
	_multimesh_instance.transform = Transform3D.IDENTITY
	_multimesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_multimesh_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_multimesh_instance.custom_aabb = AABB(Vector3(-5000.0, -5000.0, -5000.0), Vector3(10000.0, 10000.0, 10000.0))
	_multimesh_instance.multimesh = mm
	_multimesh_instance.material_override = _shader_material
	_multimesh_instance.visible = false
	add_child(_multimesh_instance)
	_multimesh_instance.global_transform = Transform3D.IDENTITY
