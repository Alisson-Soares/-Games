shader_type spatial;
render_mode cull_disabled;
// Shader do oceano básico low-poly com 4 ondas Gerstner sincronizadas e recorte para casco/cabine.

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

uniform bool boat_mask_enabled = false;
uniform mat4 boat_inv_transform = mat4(1.0);
uniform vec3 hull_bounds_min = vec3(-2.677, -0.554, -0.680);
uniform vec3 hull_bounds_max = vec3(2.648, 0.550, 0.725);
uniform float hull_bow_taper_x = -2.088;
uniform float hull_bow_tip_half_width = 0.085;
uniform vec3 cabin_box_center = vec3(-1.545, 0.78, 0.025);
uniform vec3 cabin_box_half_extents = vec3(1.375, 0.65, 0.81);

const int MAX_CALM_ZONES = 16;
uniform int calm_zone_count = 0;
uniform vec4 calm_zones[16];
uniform float coast_min_wave_scale : hint_range(0.05, 1.0) = 0.28;
uniform bool boat_calm_enabled = false;
uniform vec2 boat_calm_center = vec2(0.0);
uniform float boat_calm_inner_radius = 4.5;
uniform float boat_calm_outer_radius = 16.0;
uniform float boat_min_wave_scale : hint_range(0.1, 1.0) = 0.58;

varying float v_wave_height;
varying vec3 v_world_pos;

vec3 gerstner_offset(vec4 wave, vec2 xz, float t) {
	float k = 6.28318530718 / max(wave.w, 0.001);
	float c = sqrt(9.8 / k) * wave_speed_scale;
	vec2 d = normalize(wave.xy);
	float f = k * (dot(d, xz) - c * t);
	float a = (wave.z / k) * wave_amplitude_scale;
	return vec3(d.x * a * cos(f), a * sin(f), d.y * a * cos(f));
}

float get_wave_calm_factor(vec2 xz) {
	float factor = 1.0;
	int count = min(calm_zone_count, MAX_CALM_ZONES);
	for (int i = 0; i < count; i++) {
		vec4 zone = calm_zones[i];
		float d = length(xz - zone.xy);
		float t = smoothstep(zone.z, max(zone.w, zone.z + 0.01), d);
		factor = min(factor, mix(coast_min_wave_scale, 1.0, t));
	}
	if (boat_calm_enabled) {
		float db = length(xz - boat_calm_center);
		float tb = smoothstep(
			boat_calm_inner_radius,
			max(boat_calm_outer_radius, boat_calm_inner_radius + 0.01),
			db
		);
		factor = min(factor, mix(boat_min_wave_scale, 1.0, tb));
	}
	return factor;
}

bool is_inside_boat_water_mask(vec3 world_pos) {
	if (!boat_mask_enabled) {
		return false;
	}
	vec3 local_pos = (boat_inv_transform * vec4(world_pos, 1.0)).xyz;

	// Bloco sólido impermeável de CabinCollision: a água nunca entra na cabine.
	if (all(lessThanEqual(abs(local_pos - cabin_box_center), cabin_box_half_extents))) {
		return true;
	}

	// Recorte do interior do casco e convés respeitando o afunilamento da proa.
	if (local_pos.x >= hull_bounds_min.x && local_pos.x <= hull_bounds_max.x) {
		if (local_pos.y >= hull_bounds_min.y - 1.5 && local_pos.y <= hull_bounds_max.y) {
			float center_z = (hull_bounds_min.z + hull_bounds_max.z) * 0.5;
			float full_half_w = (hull_bounds_max.z - hull_bounds_min.z) * 0.5;
			float local_half_w = full_half_w;
			if (local_pos.x < hull_bow_taper_x) {
				float taper_span = max(hull_bow_taper_x - hull_bounds_min.x, 0.001);
				float t = clamp((local_pos.x - hull_bounds_min.x) / taper_span, 0.0, 1.0);
				local_half_w = mix(hull_bow_tip_half_width, full_half_w, t);
			}
			if (abs(local_pos.z - center_z) <= local_half_w) {
				return true;
			}
		}
	}

	return false;
}

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 disp = gerstner_offset(wave_1, world_pos.xz, wave_time);
	disp += gerstner_offset(wave_2, world_pos.xz, wave_time);
	disp += gerstner_offset(wave_3, world_pos.xz, wave_time);
	disp += gerstner_offset(wave_4, world_pos.xz, wave_time);
	disp *= get_wave_calm_factor(world_pos.xz);
	VERTEX += disp;
	v_wave_height = disp.y;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (is_inside_boat_water_mask(v_world_pos)) {
		discard;
	}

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
