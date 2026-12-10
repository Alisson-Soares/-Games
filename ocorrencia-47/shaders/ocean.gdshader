shader_type spatial;
render_mode cull_disabled;

uniform float wave_time = 0.0;

// xy = direction, z = steepness, w = wavelength (meters)
uniform vec4 wave_0 = vec4(0.9438, 0.3303, 0.16, 34.0);
uniform vec4 wave_1 = vec4(0.4472, 0.8944, 0.13, 23.0);
uniform vec4 wave_2 = vec4(-0.6549, 0.7557, 0.10, 16.0);
uniform vec4 wave_3 = vec4(0.8619, -0.5070, 0.07, 11.0);
uniform vec4 wave_4 = vec4(-0.3011, -0.9536, 0.05, 8.0);

uniform bool boat_mask_enabled = false;
uniform mat4 boat_inv_transform = mat4(1.0);
uniform vec3 hull_main_center = vec3(-0.025, -0.02, 0.36);
uniform vec3 hull_main_half = vec3(0.85, 0.48, 2.36);
uniform vec3 hull_bow_center = vec3(-0.025, -0.02, -2.29);
uniform vec3 hull_bow_half = vec3(0.85, 0.48, 0.29);
uniform float hull_keel_width_ratio = 0.73;

uniform vec3 deep_color : source_color = vec3(0.02, 0.11, 0.22);
uniform vec3 shallow_color : source_color = vec3(0.06, 0.30, 0.42);
uniform vec3 crest_color : source_color = vec3(0.76, 0.89, 0.94);

const float GRAVITY = 9.8;
const float TWO_PI = 6.28318530718;

varying float v_wave_height;
varying vec3 v_world_pos;

vec3 gerstner_wave(vec4 wave, vec2 pos, float t, inout vec3 tangent, inout vec3 binormal) {
	vec2 d = normalize(wave.xy);
	float steepness = wave.z;
	float wavelength = max(wave.w, 0.001);
	float k = TWO_PI / wavelength;
	float c = sqrt(GRAVITY / k);
	float f = k * (dot(d, pos) - c * t);
	float a = steepness / k;

	float sin_f = sin(f);
	float cos_f = cos(f);

	tangent += vec3(
		-d.x * d.x * (steepness * sin_f),
		d.x * (steepness * cos_f),
		-d.x * d.y * (steepness * sin_f)
	);
	binormal += vec3(
		-d.x * d.y * (steepness * sin_f),
		d.y * (steepness * cos_f),
		-d.y * d.y * (steepness * sin_f)
	);

	return vec3(
		d.x * (a * cos_f),
		a * sin_f,
		d.y * (a * cos_f)
	);
}

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 tangent = vec3(1.0, 0.0, 0.0);
	vec3 binormal = vec3(0.0, 0.0, 1.0);
	vec3 disp = vec3(0.0);

	disp += gerstner_wave(wave_0, world_pos.xz, wave_time, tangent, binormal);
	disp += gerstner_wave(wave_1, world_pos.xz, wave_time, tangent, binormal);
	disp += gerstner_wave(wave_2, world_pos.xz, wave_time, tangent, binormal);
	disp += gerstner_wave(wave_3, world_pos.xz, wave_time, tangent, binormal);
	disp += gerstner_wave(wave_4, world_pos.xz, wave_time, tangent, binormal);

	VERTEX += disp;
	NORMAL = normalize(cross(binormal, tangent));

	v_wave_height = disp.y;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (boat_mask_enabled) {
		vec3 local_p = (boat_inv_transform * vec4(v_world_pos, 1.0)).xyz;
		float y_min = hull_main_center.y - hull_main_half.y;
		float y_max = hull_main_center.y + hull_main_half.y;
		float z_back = hull_main_center.z + hull_main_half.z;
		float z_shoulder = hull_main_center.z - hull_main_half.z;
		float z_tip = hull_bow_center.z - hull_bow_half.z;

		if (local_p.y >= y_min && local_p.y <= y_max && local_p.z >= z_tip && local_p.z <= z_back) {
			float y_t = clamp((local_p.y - y_min) / max(y_max - y_min, 0.001), 0.0, 1.0);
			float half_x = mix(hull_main_half.x * hull_keel_width_ratio, hull_main_half.x, y_t);
			if (local_p.z < z_shoulder) {
				float bow_t = clamp((local_p.z - z_tip) / max(z_shoulder - z_tip, 0.001), 0.0, 1.0);
				half_x *= pow(bow_t, 1.25);
			}
			if (abs(local_p.x - hull_main_center.x) < half_x) {
				discard;
			}
		}
	}

	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
		float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		float snell_window = smoothstep(0.32, 0.88, ndotv);
		vec3 under_dark = vec3(0.02, 0.14, 0.22);
		vec3 under_bright = vec3(0.28, 0.62, 0.74);
		ALBEDO = mix(under_dark, under_bright, snell_window);
		ROUGHNESS = 0.15;
		METALLIC = 0.0;
		SPECULAR = 0.7;
	} else {
		float height_factor = smoothstep(-0.9, 0.9, v_wave_height);
		vec3 base_col = mix(deep_color, shallow_color, height_factor);

		float crest_factor = smoothstep(0.65, 1.35, v_wave_height) * 0.45;
		base_col = mix(base_col, crest_color, crest_factor);

		float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0) * 0.2;
		ALBEDO = mix(base_col, crest_color, fresnel);
		ROUGHNESS = 0.24;
		METALLIC = 0.05;
		SPECULAR = 0.55;
	}
}
