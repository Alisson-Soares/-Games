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
uniform vec3 cabin_box_center = vec3(-1.155, 0.937, 0.033);
uniform vec3 cabin_box_half_extents = vec3(1.186, 0.669, 0.780);

uniform bool water_mask_enabled = false;
uniform int water_mask_shape_type = 0; // 0=Box, 1=Sphere, 2=Cylinder, 3=Capsule
uniform mat4 water_mask_inv_transform = mat4(1.0);
uniform vec4 water_mask_params = vec4(2.821, 0.6815, 0.812, 0.0);
uniform vec2 water_mask_taper = vec2(0.18, 0.08);

const int MAX_BOW_TRAIL_POINTS = 36;
uniform int bow_trail_count = 0;
uniform vec4 bow_trail_pos[36];      // xy = world_xz, z = age, w = strength
uniform vec4 bow_trail_meta[36];     // x = half_width, y = max_life, z = connected_to_next
uniform vec4 bow_trail_bounds = vec4(0.0); // min_x, min_z, max_x, max_z
uniform float bow_wake_spread_speed = 2.05;
uniform float bow_wake_amplitude = 0.16;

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
varying vec3 v_mask_world_pos;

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

bool is_inside_water_mask_shape(vec3 world_pos) {
	if (!water_mask_enabled) {
		return false;
	}
	vec3 mask_local = (water_mask_inv_transform * vec4(world_pos, 1.0)).xyz;

	if (water_mask_shape_type == 0) {
		float hx = max(water_mask_params.x, 0.001);
		float hy = max(water_mask_params.y, 0.001);
		float hz = max(water_mask_params.z, 0.001);
		if (abs(mask_local.x) > hx || abs(mask_local.y) > hy) {
			return false;
		}
		float local_hz = hz;
		if (water_mask_taper.x > 0.001) {
			float taper_len = max(2.0 * hx * water_mask_taper.x, 0.001);
			float t = clamp((mask_local.x + hx) / taper_len, 0.0, 1.0);
			local_hz = mix(hz * clamp(water_mask_taper.y, 0.0, 1.0), hz, t);
		}
		return abs(mask_local.z) <= local_hz;
	}

	if (water_mask_shape_type == 1) {
		float r = max(water_mask_params.x, 0.001);
		return dot(mask_local, mask_local) <= r * r;
	}

	if (water_mask_shape_type == 2) {
		float r = max(water_mask_params.x, 0.001);
		float half_h = max(water_mask_params.y, 0.001);
		return abs(mask_local.y) <= half_h && dot(mask_local.xz, mask_local.xz) <= r * r;
	}

	if (water_mask_shape_type == 3) {
		float r = max(water_mask_params.x, 0.001);
		float seg_half_h = max(water_mask_params.y, 0.0);
		float cy = clamp(mask_local.y, -seg_half_h, seg_half_h);
		vec3 d = mask_local - vec3(0.0, cy, 0.0);
		return dot(d, d) <= r * r;
	}

	return false;
}

bool is_inside_boat_water_mask(vec3 world_pos) {
	// Bloco sólido impermeável de CabinCollision: a água nunca entra na cabine.
	if (boat_mask_enabled) {
		vec3 local_pos = (boat_inv_transform * vec4(world_pos, 1.0)).xyz;
		if (all(lessThanEqual(abs(local_pos - cabin_box_center), cabin_box_half_extents))) {
			return true;
		}
	}

	return is_inside_water_mask_shape(world_pos);
}

float evaluate_bow_wake_height(vec2 xz) {
	int count = min(bow_trail_count, MAX_BOW_TRAIL_POINTS);
	if (count < 2) {
		return 0.0;
	}
	if (xz.x < bow_trail_bounds.x || xz.x > bow_trail_bounds.z || xz.y < bow_trail_bounds.y || xz.y > bow_trail_bounds.w) {
		return 0.0;
	}

	float max_crest = 0.0;
	float max_trough = 0.0;

	for (int i = 0; i < count - 1; i++) {
		vec4 a_pos = bow_trail_pos[i];
		vec4 a_meta = bow_trail_meta[i];
		if (a_meta.z < 0.5) {
			continue;
		}
		vec4 b_pos = bow_trail_pos[i + 1];
		vec4 b_meta = bow_trail_meta[i + 1];

		vec2 ab = b_pos.xy - a_pos.xy;
		float ab_len_sq = dot(ab, ab);
		if (ab_len_sq < 0.0001 || ab_len_sq > 36.0) {
			continue;
		}

		float t = clamp(dot(xz - a_pos.xy, ab) / ab_len_sq, 0.0, 1.0);
		vec2 closest = a_pos.xy + ab * t;
		float dist = length(xz - closest);

		float age = mix(a_pos.z, b_pos.z, t);
		float max_life = max(mix(a_meta.y, b_meta.y, t), 0.01);
		if (age <= 0.0 || age >= max_life) {
			continue;
		}

		float strength = mix(a_pos.w, b_pos.w, t);
		float half_w = max(mix(a_meta.x, b_meta.x, t), 0.25);
		float life_t = clamp(age / max_life, 0.0, 1.0);
		float fade = smoothstep(0.0, 0.045, life_t) * pow(1.0 - life_t, 1.45) * strength;
		if (fade <= 0.001) {
			continue;
		}

		float crest_dist = half_w + 0.15 + bow_wake_spread_speed * pow(age, 0.88);
		float sigma = mix(1.15, 1.90, life_t);
		float d_crest = dist - crest_dist;
		float hull_guard = smoothstep(half_w * 0.4, half_w + 0.55, dist);

		float crest = exp(-(d_crest * d_crest) / (sigma * sigma)) * fade * hull_guard;
		float inner_dist = max(crest_dist - sigma * 1.15, 0.0);
		float d_trough = dist - inner_dist;
		float trough = 0.32 * exp(-(d_trough * d_trough) / (sigma * sigma * 0.9)) * fade * hull_guard;

		max_crest = max(max_crest, crest);
		max_trough = max(max_trough, trough);
	}

	return (max_crest - max_trough) * bow_wake_amplitude;
}

float evaluate_bow_wake_foam(vec2 xz) {
	int count = min(bow_trail_count, MAX_BOW_TRAIL_POINTS);
	if (count < 2) {
		return 0.0;
	}
	if (xz.x < bow_trail_bounds.x || xz.x > bow_trail_bounds.z || xz.y < bow_trail_bounds.y || xz.y > bow_trail_bounds.w) {
		return 0.0;
	}

	float max_foam = 0.0;

	for (int i = 0; i < count - 1; i++) {
		vec4 a_pos = bow_trail_pos[i];
		vec4 a_meta = bow_trail_meta[i];
		if (a_meta.z < 0.5) {
			continue;
		}
		vec4 b_pos = bow_trail_pos[i + 1];
		vec4 b_meta = bow_trail_meta[i + 1];

		vec2 ab = b_pos.xy - a_pos.xy;
		float ab_len_sq = dot(ab, ab);
		if (ab_len_sq < 0.0001 || ab_len_sq > 36.0) {
			continue;
		}

		float t = clamp(dot(xz - a_pos.xy, ab) / ab_len_sq, 0.0, 1.0);
		vec2 closest = a_pos.xy + ab * t;
		float dist = length(xz - closest);

		float age = mix(a_pos.z, b_pos.z, t);
		float max_life = max(mix(a_meta.y, b_meta.y, t), 0.01);
		if (age <= 0.0 || age >= max_life) {
			continue;
		}

		float strength = mix(a_pos.w, b_pos.w, t);
		float half_w = max(mix(a_meta.x, b_meta.x, t), 0.25);
		float life_t = clamp(age / max_life, 0.0, 1.0);
		float fade = smoothstep(0.0, 0.045, life_t) * pow(1.0 - life_t, 1.45) * strength;
		if (fade <= 0.001) {
			continue;
		}

		float crest_dist = half_w + 0.15 + bow_wake_spread_speed * pow(age, 0.88);
		float foam_sigma = mix(0.42, 0.95, life_t);
		float d_crest = dist - crest_dist;
		float arm_foam = exp(-(d_crest * d_crest) / (foam_sigma * foam_sigma));

		float inner_crest = max(crest_dist - mix(0.85, 1.65, life_t), 0.0);
		float d_inner = dist - inner_crest;
		float inner_ripple = 0.45 * exp(-(d_inner * d_inner) / (foam_sigma * foam_sigma * 0.85)) * smoothstep(0.08, 0.22, life_t);

		float wake_wash = smoothstep(crest_dist + 0.2, 0.0, dist) * 0.26 * (1.0 - life_t);

		float hull_guard = smoothstep(half_w * 0.4, half_w + 0.55, dist);
		float seg_foam = max(max(arm_foam, inner_ripple), wake_wash) * fade * hull_guard;
		max_foam = max(max_foam, seg_foam);
	}

	return clamp(max_foam, 0.0, 1.0);
}

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 disp = gerstner_offset(wave_1, world_pos.xz, wave_time);
	disp += gerstner_offset(wave_2, world_pos.xz, wave_time);
	disp += gerstner_offset(wave_3, world_pos.xz, wave_time);
	disp += gerstner_offset(wave_4, world_pos.xz, wave_time);
	disp *= get_wave_calm_factor(world_pos.xz);
	vec3 base_world_pos = (MODEL_MATRIX * vec4(VERTEX + disp, 1.0)).xyz;
	float wake_y = evaluate_bow_wake_height(base_world_pos.xz);
	VERTEX += disp + vec3(0.0, wake_y, 0.0);
	v_wave_height = disp.y + wake_y;
	v_mask_world_pos = base_world_pos;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (is_inside_boat_water_mask(v_mask_world_pos)) {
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
	vec3 base_albedo = mix(base_col, foam_color, clamp(foam_factor, 0.0, 0.35));
	float bow_foam = evaluate_bow_wake_foam(v_mask_world_pos.xz);
	ALBEDO = mix(base_albedo, foam_color, clamp(bow_foam * 0.58, 0.0, 0.60));
	ROUGHNESS = 0.22;
	SPECULAR = 0.55;
}
