shader_type spatial;
render_mode cull_disabled;
// Shader do oceano básico low-poly com 4 ondas Gerstner sincronizadas com OceanWavesNode.

uniform float wave_time = 0.0;
uniform float wave_speed_scale = 1.0;
uniform float wave_amplitude_scale = 1.0;

uniform vec4 wave_1 = vec4(1.0, 0.35, 0.16, 26.0);
uniform vec4 wave_2 = vec4(0.3, 0.95, 0.13, 17.0);
uniform vec4 wave_3 = vec4(-0.65, 0.75, 0.10, 11.0);
uniform vec4 wave_4 = vec4(0.85, -0.5, 0.08, 6.5);

uniform vec3 deep_color : source_color = vec3(0.02, 0.055, 0.085);
uniform vec3 crest_color : source_color = vec3(0.07, 0.14, 0.18);
uniform vec3 foam_color : source_color = vec3(0.55, 0.64, 0.68);

varying float v_wave_height;

vec3 gerstner_offset(vec4 wave, vec2 xz, float t) {
	float k = 6.28318530718 / max(wave.w, 0.001);
	float c = sqrt(9.8 / k) * wave_speed_scale;
	vec2 d = normalize(wave.xy);
	float f = k * (dot(d, xz) - c * t);
	float a = (wave.z / k) * wave_amplitude_scale;
	return vec3(d.x * a * cos(f), a * sin(f), d.y * a * cos(f));
}

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 disp = gerstner_offset(wave_1, world_pos.xz, wave_time);
	disp += gerstner_offset(wave_2, world_pos.xz, wave_time);
	disp += gerstner_offset(wave_3, world_pos.xz, wave_time);
	disp += gerstner_offset(wave_4, world_pos.xz, wave_time);
	VERTEX += disp;
	v_wave_height = disp.y;
}

void fragment() {
	vec3 flat_normal = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(flat_normal, VIEW) < 0.0) {
		flat_normal = -flat_normal;
	}
	NORMAL = flat_normal;

	float height_factor = clamp((v_wave_height + 0.5) * 0.65, 0.0, 1.0);
	vec3 base_col = mix(deep_color, crest_color, height_factor);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float foam_factor = smoothstep(0.68, 1.0, height_factor) * 0.25 + fresnel * 0.12;
	ALBEDO = mix(base_col, foam_color, clamp(foam_factor, 0.0, 0.35));
	ROUGHNESS = 0.22;
	SPECULAR = 0.55;
}
