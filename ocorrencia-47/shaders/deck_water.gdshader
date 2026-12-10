shader_type spatial;
render_mode blend_mix, cull_disabled;

uniform float fill_ratio = 0.0;
uniform float wave_time = 0.0;
uniform float agitation = 0.0;
uniform vec2 slosh_tilt = vec2(0.0, 0.0);

uniform vec3 deep_color : source_color = vec3(0.03, 0.14, 0.24);
uniform vec3 shallow_color : source_color = vec3(0.07, 0.31, 0.42);
uniform vec3 foam_color : source_color = vec3(0.76, 0.89, 0.94);

varying float v_depth;
varying vec2 v_uv_norm;
varying float v_agitation_ripple;

void vertex() {
	float nx = clamp(VERTEX.x / 0.78, -1.0, 1.0);
	float nz = clamp(VERTEX.z / 1.38, -1.0, 1.0);
	float v_aft = nz * 0.5 + 0.5;

	float floor_y = mix(0.188, 0.116, v_aft);
	float clamped_fill = clamp(fill_ratio, 0.0, 1.0);
	float surface_y = mix(0.114, 0.258, clamped_fill);
	float slosh_scale = smoothstep(0.02, 0.25, clamped_fill);
	float slosh_h = (nx * slosh_tilt.x + nz * slosh_tilt.y) * slosh_scale;

	float ripple_amp = (0.004 + 0.011 * clamp(agitation, 0.0, 1.0)) * smoothstep(0.03, 0.22, clamped_fill);
	float p1 = VERTEX.x * 5.2 + VERTEX.z * 3.8 + wave_time * 4.4;
	float p2 = VERTEX.x * -4.1 + VERTEX.z * 6.4 - wave_time * 3.7;
	float ripple = (sin(p1) * 0.6 + cos(p2) * 0.4) * ripple_amp;

	float dh_dx = (slosh_tilt.x * slosh_scale) / 0.78 + (cos(p1) * 5.2 * 0.6 - sin(p2) * (-4.1) * 0.4) * ripple_amp;
	float dh_dz = (slosh_tilt.y * slosh_scale) / 1.38 + (cos(p1) * 3.8 * 0.6 - sin(p2) * 6.4 * 0.4) * ripple_amp;
	NORMAL = normalize(vec3(-dh_dx, 1.0, -dh_dz));

	float raw_y = surface_y + slosh_h + ripple;
	v_depth = raw_y - floor_y;
	v_uv_norm = vec2(nx, nz);
	v_agitation_ripple = abs(ripple) * 35.0;

	VERTEX.y = clamp(max(raw_y, floor_y + 0.004), 0.118, 0.274);
}

void fragment() {
	float puddle_mask = smoothstep(-0.005, 0.018, v_depth);
	if (puddle_mask < 0.01) {
		discard;
	}

	float edge_x = 1.0 - smoothstep(0.88, 1.0, abs(v_uv_norm.x));
	float edge_z = 1.0 - smoothstep(0.90, 1.0, abs(v_uv_norm.y));
	float depth_t = clamp(v_depth / 0.11, 0.0, 1.0);

	vec3 base_col = mix(shallow_color, deep_color, depth_t);
	float shore_foam = (1.0 - smoothstep(0.0, 0.035, v_depth)) * 0.45;
	float foam = clamp(shore_foam + clamp(agitation, 0.0, 1.0) * 0.42 + v_agitation_ripple * 0.25, 0.0, 0.72);
	vec3 col = mix(base_col, foam_color, foam);

	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0) * 0.24;
	ALBEDO = mix(col, foam_color, fresnel);
	ALPHA = clamp(puddle_mask * edge_x * edge_z * mix(0.46, 0.84, depth_t), 0.0, 0.86);
	ROUGHNESS = mix(0.14, 0.36, foam);
	METALLIC = 0.04;
	SPECULAR = 0.65;
}
