class_name WaterLightInfluence
extends Node3D
## Marca fontes de luz capazes de penetrar a superfície do oceano e fornece seus parâmetros e feixe submerso.

const BEAM_SHADER: Shader = preload("res://map/ocean/water_light_beam.gdshader")
const BEAM_RADIAL_SEGMENTS: int = 14

enum LightType {
	SPOT = 0,
	OMNI = 1,
	DIRECTIONAL = 2,
}

@export var enabled: bool = true
@export_range(1.0, 120.0, 0.5) var penetration_depth: float = 28.0
@export_range(0.0, 4.0, 0.05) var underwater_intensity_scale: float = 1.0
@export_range(0.0, 3.0, 0.05) var surface_brighten_strength: float = 1.0
@export_range(0.0, 0.95, 0.02) var refraction_downward_bias: float = 0.44
@export_range(0.5, 3.0, 0.05) var depth_attenuation_curve: float = 1.35

@export_group("Overrides")
@export var color_override: Color = Color(0.0, 0.0, 0.0, 0.0)
@export var custom_range_override: float = -1.0
@export var custom_angle_degrees_override: float = -1.0

@export_group("Underwater Volumetric Beam")
@export var volumetric_beam_enabled: bool = true
@export_range(0.0, 1.0, 0.02) var volumetric_beam_opacity: float = 0.24

static var _shared_beam_mesh: ArrayMesh = null
var _beam_instances: Array[MeshInstance3D] = []


func _enter_tree() -> void:
	if not is_in_group(&"water_light_influence"):
		add_to_group(&"water_light_influence")


func _exit_tree() -> void:
	for beam: MeshInstance3D in _beam_instances:
		if is_instance_valid(beam):
			beam.queue_free()
	_beam_instances.clear()


func collect_active_lights(water_level_y: float = 0.0) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	if not enabled or not is_inside_tree() or not is_visible_in_tree():
		return results

	var lights: Array[Light3D] = []
	_collect_child_lights(self, lights)

	for light: Light3D in lights:
		if not is_instance_valid(light) or not light.is_inside_tree() or not light.is_visible_in_tree():
			continue
		if light.light_energy <= 0.001:
			continue

		var entry: Dictionary = _build_light_entry(light, water_level_y)
		if not entry.is_empty():
			results.append(entry)

	return results


func update_underwater_beams(
	water_level_y: float,
	underwater_blend: float,
	entries: Array[Dictionary]
) -> void:
	var show_beams: bool = (
		enabled
		and volumetric_beam_enabled
		and is_inside_tree()
		and underwater_blend > 0.01
		and not entries.is_empty()
	)
	if not show_beams:
		for beam: MeshInstance3D in _beam_instances:
			if is_instance_valid(beam):
				beam.visible = false
		return

	var needed: int = 0
	for entry: Dictionary in entries:
		if int(entry["light_type"]) != LightType.DIRECTIONAL:
			needed += 1

	_ensure_beam_pool(needed)

	var beam_idx: int = 0
	for entry: Dictionary in entries:
		if int(entry["light_type"]) == LightType.DIRECTIONAL:
			continue
		if beam_idx >= _beam_instances.size():
			break

		var beam: MeshInstance3D = _beam_instances[beam_idx]
		beam_idx += 1
		_apply_beam_entry(beam, entry, water_level_y, underwater_blend)

	for i: int in range(beam_idx, _beam_instances.size()):
		var extra_beam: MeshInstance3D = _beam_instances[i]
		if is_instance_valid(extra_beam):
			extra_beam.visible = false


func _collect_child_lights(root: Node, out_lights: Array[Light3D]) -> void:
	for child: Node in root.get_children():
		if child is WaterLightInfluence:
			continue
		if child is Light3D:
			out_lights.append(child as Light3D)
		_collect_child_lights(child, out_lights)


func _build_light_entry(light: Light3D, water_level_y: float) -> Dictionary:
	var pos: Vector3 = light.global_position
	var col: Color = _resolve_normalized_color(light.light_color)
	var light_type: int = LightType.OMNI
	var dir: Vector3 = Vector3.DOWN
	var light_range: float = 16.0
	var spot_angle_deg: float = 35.0
	var inner_angle_deg: float = 14.0
	var intensity: float = 1.0

	if light is SpotLight3D:
		var spot: SpotLight3D = light as SpotLight3D
		light_type = LightType.SPOT
		dir = -spot.global_transform.basis.z.normalized()
		light_range = custom_range_override if custom_range_override > 0.0 else spot.spot_range
		spot_angle_deg = (
			custom_angle_degrees_override
			if custom_angle_degrees_override > 0.0
			else spot.spot_angle
		)
		spot_angle_deg = clampf(spot_angle_deg, 2.0, 88.0)
		var atten_factor: float = clampf(spot.spot_angle_attenuation, 0.1, 2.0)
		inner_angle_deg = clampf(spot_angle_deg * (0.48 / clampf(atten_factor, 0.5, 1.5)), 1.0, spot_angle_deg - 1.0)
		intensity = clampf(spot.light_energy / 7.0, 0.0, 3.0) * underwater_intensity_scale
	elif light is OmniLight3D:
		var omni: OmniLight3D = light as OmniLight3D
		light_type = LightType.OMNI
		dir = Vector3.DOWN
		light_range = custom_range_override if custom_range_override > 0.0 else omni.omni_range
		spot_angle_deg = 65.0
		inner_angle_deg = 25.0
		intensity = clampf(omni.light_energy / 3.0, 0.0, 3.0) * underwater_intensity_scale
	elif light is DirectionalLight3D:
		var dir_light: DirectionalLight3D = light as DirectionalLight3D
		light_type = LightType.DIRECTIONAL
		dir = -dir_light.global_transform.basis.z.normalized()
		light_range = 1000.0
		spot_angle_deg = 85.0
		inner_angle_deg = 45.0
		intensity = clampf(dir_light.light_energy, 0.0, 3.0) * underwater_intensity_scale
	else:
		return {}

	var refracted_dir: Vector3 = (
		dir.normalized()
		if (pos.y <= water_level_y and light_type == LightType.SPOT)
		else _compute_refracted_direction(dir, light_type)
	)
	var spot_angle_rad: float = deg_to_rad(spot_angle_deg)
	var inner_angle_rad: float = deg_to_rad(inner_angle_deg)
	var cos_outer: float = cos(spot_angle_rad)
	var cos_inner: float = cos(inner_angle_rad)

	var entry_info: Dictionary = _compute_surface_entry(pos, dir, light_type, light_range, spot_angle_rad, water_level_y)
	var entry_point: Vector3 = entry_info["point"] as Vector3
	var entry_radius: float = float(entry_info["radius"])

	return {
		"position": pos,
		"direction": dir,
		"refracted_direction": refracted_dir,
		"entry_point": entry_point,
		"entry_radius": entry_radius,
		"light_type": light_type,
		"range": maxf(light_range, 0.5),
		"penetration_depth": maxf(penetration_depth, 1.0),
		"cos_outer": cos_outer,
		"cos_inner": cos_inner,
		"spot_angle_rad": spot_angle_rad,
		"depth_curve": depth_attenuation_curve,
		"intensity": intensity,
		"surface_strength": surface_brighten_strength,
		"color": col,
	}


func _resolve_normalized_color(raw_color: Color) -> Color:
	if color_override.a > 0.01:
		return Color(
			clampf(color_override.r, 0.0, 1.0),
			clampf(color_override.g, 0.0, 1.0),
			clampf(color_override.b, 0.0, 1.0),
			1.0
		)
	var max_comp: float = maxf(raw_color.r, maxf(raw_color.g, raw_color.b))
	if max_comp > 1.0:
		return Color(
			raw_color.r / max_comp,
			raw_color.g / max_comp,
			raw_color.b / max_comp,
			1.0
		)
	return Color(raw_color.r, raw_color.g, raw_color.b, 1.0)


func _compute_refracted_direction(dir: Vector3, light_type: int) -> Vector3:
	if light_type == LightType.OMNI:
		return Vector3.DOWN
	var refracted := Vector3(
		dir.x,
		minf(dir.y, -0.08) - refraction_downward_bias,
		dir.z
	)
	if refracted.length_squared() < 0.0001:
		return Vector3.DOWN
	return refracted.normalized()


func _compute_surface_entry(
	light_pos: Vector3,
	dir: Vector3,
	light_type: int,
	light_range: float,
	spot_angle_rad: float,
	water_level_y: float
) -> Dictionary:
	if light_pos.y <= water_level_y:
		return {
			"point": light_pos,
			"radius": 0.45,
		}

	if light_type == LightType.OMNI:
		var height_above: float = light_pos.y - water_level_y
		var omni_r: float = sqrt(maxf(light_range * light_range - height_above * height_above, 1.0))
		return {
			"point": Vector3(light_pos.x, water_level_y, light_pos.z),
			"radius": clampf(omni_r * 0.65, 1.5, 16.0),
		}

	var horiz_dir := Vector3(dir.x, 0.0, dir.z)
	var horiz_len: float = horiz_dir.length()
	var t_hit: float = minf(light_range * 0.35, 14.0)
	if dir.y < -0.05:
		t_hit = minf((water_level_y - light_pos.y) / dir.y, light_range * 0.65)
	elif horiz_len > 0.001:
		var height_above_spot: float = light_pos.y - water_level_y
		t_hit = clampf(height_above_spot / maxf(sin(spot_angle_rad), 0.2), 3.0, light_range * 0.45)

	var hit_pt: Vector3 = light_pos + dir * t_hit
	hit_pt.y = water_level_y
	var cone_r: float = clampf(t_hit * tan(spot_angle_rad) * 1.15, 2.0, 14.0)
	return {
		"point": hit_pt,
		"radius": cone_r,
	}


func _ensure_beam_pool(needed: int) -> void:
	if _shared_beam_mesh == null:
		_shared_beam_mesh = _create_unit_beam_mesh()

	while _beam_instances.size() < needed:
		var mi := MeshInstance3D.new()
		mi.name = "WaterLightBeam_%d" % _beam_instances.size()
		mi.top_level = true
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.custom_aabb = AABB(Vector3(-48.0, -140.0, -48.0), Vector3(96.0, 150.0, 96.0))
		mi.mesh = _shared_beam_mesh

		var mat := ShaderMaterial.new()
		mat.shader = BEAM_SHADER
		mi.material_override = mat
		mi.visible = false
		add_child(mi)
		_beam_instances.append(mi)


func _apply_beam_entry(
	beam: MeshInstance3D,
	entry: Dictionary,
	water_level_y: float,
	underwater_blend: float
) -> void:
	var pos: Vector3 = entry["position"] as Vector3
	var dir: Vector3 = entry["direction"] as Vector3
	var refracted_dir: Vector3 = (entry["refracted_direction"] as Vector3).normalized()
	var entry_pt: Vector3 = entry["entry_point"] as Vector3
	var entry_r: float = float(entry["entry_radius"])
	var pen_depth: float = float(entry["penetration_depth"])
	var light_range: float = float(entry["range"])
	var spot_angle_rad: float = float(entry["spot_angle_rad"])
	var light_type: int = int(entry["light_type"])
	var col: Color = entry["color"] as Color

	var dy_ref: float = maxf(-refracted_dir.y, 0.14)
	var beam_len: float = minf(pen_depth, pen_depth / dy_ref * 0.9)
	beam_len = clampf(beam_len, 4.0, pen_depth * 1.4)

	var top_r: float = maxf(entry_r * 1.35, 2.2)
	var spread_tan: float = tan(clampf(spot_angle_rad, 0.08, 1.15))
	var bottom_r: float = top_r + beam_len * (0.65 if light_type == LightType.OMNI else spread_tan * 0.85)

	var y_axis: Vector3 = -refracted_dir
	var ref_up: Vector3 = Vector3.FORWARD if absf(y_axis.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var x_axis: Vector3 = y_axis.cross(ref_up).normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()

	var origin: Vector3 = entry_pt + Vector3(0.0, 0.05, 0.0) if pos.y >= water_level_y else pos
	beam.global_transform = Transform3D(Basis(x_axis, y_axis, z_axis), origin)

	var mat: ShaderMaterial = beam.material_override as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter(&"light_pos_range", Vector4(pos.x, pos.y, pos.z, light_range))
		mat.set_shader_parameter(&"light_dir_type", Vector4(dir.x, dir.y, dir.z, float(light_type)))
		mat.set_shader_parameter(&"light_refract_depth", Vector4(refracted_dir.x, refracted_dir.y, refracted_dir.z, pen_depth))
		mat.set_shader_parameter(
			&"light_angles_curve",
			Vector4(
				float(entry["cos_outer"]),
				float(entry["cos_inner"]),
				float(entry["depth_curve"]),
				float(entry["surface_strength"])
			)
		)
		mat.set_shader_parameter(&"light_color_energy", Vector4(col.r, col.g, col.b, float(entry["intensity"])))
		mat.set_shader_parameter(&"water_level_y", water_level_y)
		mat.set_shader_parameter(&"camera_underwater_blend", underwater_blend)
		mat.set_shader_parameter(&"beam_opacity", volumetric_beam_opacity)
		mat.set_shader_parameter(&"beam_top_radius", top_r)
		mat.set_shader_parameter(&"beam_bottom_radius", bottom_r)
		mat.set_shader_parameter(&"beam_length", beam_len)

	beam.visible = true


static func _create_unit_beam_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i: int in range(BEAM_RADIAL_SEGMENTS):
		var a0: float = (float(i) / float(BEAM_RADIAL_SEGMENTS)) * TAU
		var a1: float = (float(i + 1) / float(BEAM_RADIAL_SEGMENTS)) * TAU
		var n0 := Vector3(cos(a0), 0.0, sin(a0))
		var n1 := Vector3(cos(a1), 0.0, sin(a1))

		var t0 := Vector3(n0.x, 0.0, n0.z)
		var t1 := Vector3(n1.x, 0.0, n1.z)
		var b0 := Vector3(n0.x, -1.0, n0.z)
		var b1 := Vector3(n1.x, -1.0, n1.z)

		var u0: float = float(i) / float(BEAM_RADIAL_SEGMENTS)
		var u1: float = float(i + 1) / float(BEAM_RADIAL_SEGMENTS)

		st.set_normal(n0)
		st.set_uv(Vector2(u0, 0.0))
		st.add_vertex(t0)

		st.set_normal(n1)
		st.set_uv(Vector2(u1, 0.0))
		st.add_vertex(t1)

		st.set_normal(n1)
		st.set_uv(Vector2(u1, 1.0))
		st.add_vertex(b1)

		st.set_normal(n0)
		st.set_uv(Vector2(u0, 0.0))
		st.add_vertex(t0)

		st.set_normal(n1)
		st.set_uv(Vector2(u1, 1.0))
		st.add_vertex(b1)

		st.set_normal(n0)
		st.set_uv(Vector2(u0, 1.0))
		st.add_vertex(b0)

	return st.commit()
