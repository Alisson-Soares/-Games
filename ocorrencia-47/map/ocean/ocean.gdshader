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
uniform int water_mask_shape_type = 0; // 0=Box, 1=Sphere, 2=Cylinder, 3=Capsule, 4=Convex
uniform mat4 water_mask_inv_transform = mat4(1.0);
uniform vec4 water_mask_params = vec4(2.821, 0.6815, 0.812, 0.0);
uniform vec2 water_mask_taper = vec2(0.0, 1.0);
const int MAX_MASK_PLANES = 24;
uniform int water_mask_plane_count = 0;
uniform vec4 water_mask_planes[24];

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

uniform bool wave_variation_enabled = true;
uniform float wave_variation_scale = 0.018;
uniform vec2 wave_variation_drift = vec2(0.011, 0.007);
uniform float wave_variation_min = 0.42;
uniform float wave_variation_max = 1.42;
uniform float boat_max_variation_scale = 1.0;
uniform vec4 wave_variation_seed_offset = vec4(13.7, -27.4, -41.2, 19.8);

const int MAX_WATER_LIGHTS = 8;
uniform int water_light_count = 0;
uniform vec4 water_light_pos_range[8];
uniform vec4 water_light_dir_type[8];
uniform vec4 water_light_refract_depth[8];
uniform vec4 water_light_angles_curve[8];
uniform vec4 water_light_color_energy[8];
uniform vec4 water_light_entry_radius[8];
uniform float water_level_y = 0.0;
uniform float camera_underwater_blend = 0.0;

uniform vec3 surface_light_tint : source_color = vec3(0.46, 0.68, 0.78);
uniform float surface_light_brighten : hint_range(0.0, 2.5) = 1.1;
uniform vec3 underwater_ceiling_color : source_color = vec3(0.012, 0.032, 0.052);
uniform vec3 underwater_light_tint : source_color = vec3(0.75, 0.92, 0.98);
uniform float underwater_origin_intensity : hint_range(0.0, 4.0) = 1.85;
uniform float underwater_light_wave_warp : hint_range(0.0, 1.5) = 0.42;
uniform float underwater_light_facet_contrast : hint_range(0.0, 1.0) = 0.72;
uniform float underwater_light_noise_strength : hint_range(0.0, 1.0) = 0.55;
uniform float underwater_light_noise_scale : hint_range(0.2, 8.0) = 1.65;
uniform float underwater_light_noise_speed : hint_range(0.0, 3.0) = 0.45;

// Etapa 4: direção solar real (sem shadowing com shader_globals/sun_dir) e cor/intensidade efetiva do astro.
uniform vec3 solar_dir = vec3(0.0, 0.5, -0.866);
uniform vec3 lunar_dir = vec3(0.0, 0.5, 0.866);
uniform vec3 surface_solar_color : source_color = vec3(0.89, 0.93, 0.98);
uniform vec3 surface_solar_horizon_color : source_color = vec3(0.40, 0.50, 0.59);
uniform float surface_solar_intensity : hint_range(0.0, 2.0) = 0.85;
uniform vec3 surface_moon_color : source_color = vec3(0.55, 0.68, 0.88);
uniform float surface_moon_intensity : hint_range(0.0, 2.0) = 0.0;
uniform float surface_rain_weight : hint_range(0.0, 1.0) = 0.0;

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float l = length(v);
	return l > 0.0001 ? (v / l) : fallback;
}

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

float get_coast_calm_factor(vec2 xz) {
	float factor = 1.0;
	int count = min(calm_zone_count, MAX_CALM_ZONES);
	for (int i = 0; i < count; i++) {
		vec4 zone = calm_zones[i];
		float d = length(xz - zone.xy);
		float t = smoothstep(zone.z, max(zone.w, zone.z + 0.01), d);
		factor = min(factor, mix(coast_min_wave_scale, 1.0, t));
	}
	return factor;
}

float get_boat_calm_proximity(vec2 xz) {
	if (!boat_calm_enabled) {
		return 0.0;
	}
	float db = length(xz - boat_calm_center);
	float tb = smoothstep(
		boat_calm_inner_radius,
		max(boat_calm_outer_radius, boat_calm_inner_radius + 0.01),
		db
	);
	return 1.0 - tb;
}

float get_wave_calm_factor(vec2 xz) {
	float factor = get_coast_calm_factor(xz);
	if (boat_calm_enabled) {
		float boat_prox = get_boat_calm_proximity(xz);
		factor = min(factor, mix(1.0, boat_min_wave_scale, boat_prox));
	}
	return factor;
}

float wave_hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float wave_value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = wave_hash21(i);
	float b = wave_hash21(i + vec2(1.0, 0.0));
	float c = wave_hash21(i + vec2(0.0, 1.0));
	float d = wave_hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

vec2 get_wave_variation_factors(vec2 xz, float t) {
	if (!wave_variation_enabled) {
		return vec2(1.0);
	}
	float s = max(wave_variation_scale, 0.0005);
	float n1 = wave_value_noise(xz * s + wave_variation_drift * t + wave_variation_seed_offset.xy);
	float n2 = wave_value_noise(xz * (s * 2.15) - wave_variation_drift * (t * 1.45) + wave_variation_seed_offset.zw);
	float swell_mod = mix(wave_variation_min, wave_variation_max, smoothstep(0.18, 0.84, n1 * 0.68 + n2 * 0.32));
	float chop_mod = mix(wave_variation_min * 0.72, wave_variation_max * 1.12, smoothstep(0.20, 0.82, n1 * 0.55 + n2 * 0.45));

	float boat_prox = get_boat_calm_proximity(xz);
	if (boat_prox > 0.001) {
		swell_mod = mix(swell_mod, min(swell_mod, boat_max_variation_scale), boat_prox);
		chop_mod = mix(chop_mod, min(chop_mod, boat_max_variation_scale), boat_prox);
	}

	float coast_factor = get_coast_calm_factor(xz);
	float coast_t = smoothstep(coast_min_wave_scale, 1.0, coast_factor);
	swell_mod = mix(min(swell_mod, 1.0), swell_mod, coast_t);
	chop_mod = mix(min(chop_mod, 1.0), chop_mod, coast_t);

	return vec2(swell_mod, chop_mod);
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

	if (water_mask_shape_type == 4) {
		int p_count = min(water_mask_plane_count, MAX_MASK_PLANES);
		if (p_count <= 0) {
			return false;
		}
		for (int i = 0; i < p_count; i++) {
			vec4 pl = water_mask_planes[i];
			if (dot(pl.xyz, mask_local) + pl.w > 0.0) {
				return false;
			}
		}
		return true;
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

		float wake_wash = (1.0 - smoothstep(0.0, crest_dist + 0.2, dist)) * 0.26 * (1.0 - life_t);

		float hull_guard = smoothstep(half_w * 0.4, half_w + 0.55, dist);
		float seg_foam = max(max(arm_foam, inner_ripple), wake_wash) * fade * hull_guard;
		max_foam = max(max_foam, seg_foam);
	}

	return clamp(max_foam, 0.0, 1.0);
}

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float calm_factor = get_wave_calm_factor(world_pos.xz);
	vec2 var_factors = get_wave_variation_factors(world_pos.xz, wave_time);
	vec3 swell_disp = gerstner_offset(wave_1, world_pos.xz, wave_time) + gerstner_offset(wave_2, world_pos.xz, wave_time);
	vec3 chop_disp = gerstner_offset(wave_3, world_pos.xz, wave_time) + gerstner_offset(wave_4, world_pos.xz, wave_time);
	vec3 disp = (swell_disp * var_factors.x + chop_disp * var_factors.y) * calm_factor;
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

	vec3 view_up_fallback = safe_normalize(NORMAL, vec3(0.0, 1.0, 0.0));
	vec3 d_pos_x = dFdx(VERTEX);
	vec3 d_pos_y = dFdy(VERTEX);
	float dx_len_sq = dot(d_pos_x, d_pos_x);
	float dy_len_sq = dot(d_pos_y, d_pos_y);
	vec3 flat_normal = view_up_fallback;
	if (dx_len_sq > 1e-20 && dy_len_sq > 1e-20) {
		vec3 raw_normal = cross(d_pos_x * inversesqrt(dx_len_sq), d_pos_y * inversesqrt(dy_len_sq));
		float rn_len_sq = dot(raw_normal, raw_normal);
		if (rn_len_sq > 1e-8) {
			flat_normal = raw_normal * inversesqrt(rn_len_sq);
		}
	}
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
	vec3 surface_albedo = mix(base_albedo, foam_color, clamp(bow_foam * 0.58, 0.0, 0.60));

	vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
	vec3 world_normal = safe_normalize((INV_VIEW_MATRIX * vec4(flat_normal, 0.0)).xyz, vec3(0.0, 1.0, 0.0));
	bool is_cam_below_surface = (!FRONT_FACING) && (cam_pos.y < v_world_pos.y - 0.02);
	float underwater_view = clamp(max(camera_underwater_blend, is_cam_below_surface ? 1.0 : 0.0), 0.0, 1.0);

	int active_lights = min(water_light_count, MAX_WATER_LIGHTS);

	// 1) Superfície vista de fora: WaterLightInfluence clareia apenas a superfície, mantendo o interior opaco.
	float surface_hit_strength = 0.0;
	vec3 surface_hit_color = vec3(0.0);
	if (underwater_view < 0.995 && active_lights > 0) {
		for (int i = 0; i < active_lights; i++) {
			vec3 light_pos = water_light_pos_range[i].xyz;
			float light_range = max(water_light_pos_range[i].w, 0.1);
			vec3 spot_dir = safe_normalize(water_light_dir_type[i].xyz, vec3(0.0, -1.0, 0.0));
			int light_type = int(water_light_dir_type[i].w + 0.5);
			float intensity = max(water_light_color_energy[i].a, 0.0);
			float surf_strength = max(water_light_angles_curve[i].w, 0.0);
			if (intensity <= 0.001 || surf_strength <= 0.001) {
				continue;
			}

			vec3 to_surf = v_world_pos - light_pos;
			float dist = length(to_surf);
			if (dist >= light_range) {
				continue;
			}
			vec3 ray_dir = to_surf / max(dist, 0.0001);
			float atten = pow(clamp(1.0 - dist / light_range, 0.0, 1.0), 1.35);
			float cone = 1.0;
			if (light_type == 0) {
				float cos_outer = water_light_angles_curve[i].x;
				float cos_inner = max(water_light_angles_curve[i].y, cos_outer + 0.005);
				cone = smoothstep(cos_outer, cos_inner, dot(ray_dir, spot_dir));
			} else if (light_type == 2) {
				atten = 1.0;
				cone = max(dot(world_normal, -spot_dir), 0.0);
			}
			float facet_lit = mix(0.65, 1.0, clamp(dot(world_normal, -ray_dir), 0.0, 1.0));
			float hit = cone * atten * facet_lit * intensity * surf_strength;
			surface_hit_strength += hit;
			surface_hit_color += water_light_color_energy[i].rgb * hit;
		}
	}

	float hit_t = clamp(surface_hit_strength * 0.85 * surface_light_brighten, 0.0, 1.0);
	vec3 avg_surface_col = surface_hit_strength > 0.001 ? (surface_hit_color / surface_hit_strength) : vec3(1.0);
	vec3 lit_surface_col = mix(surface_light_tint * avg_surface_col, foam_color * avg_surface_col, 0.35 + fresnel * 0.25);
	surface_albedo = mix(surface_albedo, clamp(lit_surface_col, vec3(0.0), vec3(1.0)), hit_t * 0.88);
	vec3 surface_light_emission = avg_surface_col * surface_light_tint * hit_t * 0.42;

	// 1B) Influência solar/lunar externa (facetas, cristas voltadas ao astro e Fresnel rasante; interior opaco).
	vec3 s_dir = safe_normalize(solar_dir, vec3(0.0, 0.5, -0.866));
	vec3 m_dir = safe_normalize(lunar_dir, safe_normalize(-s_dir, vec3(0.0, 1.0, 0.0)));
	float rain_w = clamp(surface_rain_weight, 0.0, 1.0);
	float sol_int = max(surface_solar_intensity, 0.0);
	float moon_int = max(surface_moon_intensity, 0.0);
	vec3 ext_celestial_emission = vec3(0.0);

	if (underwater_view < 0.995) {
		vec3 world_view_dir = safe_normalize(cam_pos - v_world_pos, vec3(0.0, 1.0, 0.0));
		float rain_spec_damp = mix(1.0, 0.30, rain_w);

		if (sol_int > 0.001) {
			float s_ndotl = clamp(dot(world_normal, s_dir), 0.0, 1.0);
			vec3 s_half = safe_normalize(s_dir + world_view_dir, vec3(0.0, 1.0, 0.0));
			float s_ndoth = clamp(dot(world_normal, s_half), 0.0, 1.0);
			float s_glint = pow(max(s_ndoth, 0.0), 64.0) * 0.85 + pow(max(s_ndoth, 0.0), 14.0) * 0.24;
			float s_crest_lit = smoothstep(0.32, 0.92, height_factor) * pow(max(s_ndotl, 0.0), 1.8) * 0.30;
			float s_grazing = pow(max(fresnel, 0.0), 1.1) * (0.28 + 0.72 * pow(max(s_ndotl, 0.0), 1.2));
			vec3 sol_spec_col = mix(
				surface_solar_horizon_color,
				surface_solar_color,
				clamp(pow(max(s_ndoth, 0.0), 6.0) + 0.35, 0.0, 1.0)
			);
			ext_celestial_emission += (
				sol_spec_col * s_glint
				+ surface_solar_color * s_crest_lit * 0.45
				+ surface_solar_horizon_color * s_grazing * 0.32
			) * sol_int * rain_spec_damp;
		}

		float twilight_grazing = smoothstep(-0.16, 0.0, s_dir.y) * (1.0 - smoothstep(0.0, 0.045, s_dir.y));
		if (twilight_grazing > 0.001) {
			ext_celestial_emission += surface_solar_horizon_color * fresnel * 0.14 * twilight_grazing * (1.0 - rain_w * 0.75);
		}

		if (moon_int > 0.001) {
			float m_ndotl = clamp(dot(world_normal, m_dir), 0.0, 1.0);
			vec3 m_half = safe_normalize(m_dir + world_view_dir, vec3(0.0, 1.0, 0.0));
			float m_ndoth = clamp(dot(world_normal, m_half), 0.0, 1.0);
			float m_glint = pow(max(m_ndoth, 0.0), 56.0) * 0.65 + pow(max(m_ndoth, 0.0), 12.0) * 0.18;
			float m_grazing = fresnel * (0.20 + 0.65 * m_ndotl) * 0.22;
			ext_celestial_emission += surface_moon_color * (m_glint + m_grazing) * moon_int * mix(1.0, 0.25, rain_w);
		}
	}

	vec3 surface_emission = surface_light_emission + ext_celestial_emission;

	// 2) Submerso olhando de baixo para cima: mostra a origem da luz atravessando a superfície.
	float cam_depth = max(water_level_y - cam_pos.y, 0.0);
	float ceiling_atten = exp(-cam_depth * 0.045);
	vec3 uw_albedo = underwater_ceiling_color * mix(0.22, 1.0, ceiling_atten);
	uw_albedo *= (0.85 + 0.30 * clamp(abs(world_normal.y), 0.0, 1.0));
	vec3 uw_emission = vec3(0.0);

	if (underwater_view > 0.005 && active_lights > 0) {
		vec3 cam_to_surf = safe_normalize(v_world_pos - cam_pos, vec3(0.0, 1.0, 0.0));
		float dist_cam_surf = length(v_world_pos - cam_pos);
		vec2 normal_tilt = world_normal.xz;
		float noise_scale = max(underwater_light_noise_scale, 0.1);
		float noise_drift = wave_time * underwater_light_noise_speed;
		vec2 uv_a = v_world_pos.xz * noise_scale + vec2(noise_drift * 0.65, -noise_drift * 0.42);
		vec2 uv_b = vec2(v_world_pos.x * 0.72 - v_world_pos.z * 0.69, v_world_pos.x * 0.69 + v_world_pos.z * 0.72) * (noise_scale * 1.95) + vec2(-noise_drift * 0.51, noise_drift * 0.77);
		float n_a = wave_value_noise(uv_a);
		float n_b = wave_value_noise(uv_b);
		float surf_noise = n_a * 0.62 + n_b * 0.38;
		float noise_signed = surf_noise * 2.0 - 1.0;
		vec2 noise_vec = vec2(n_a * 2.0 - 1.0, n_b * 2.0 - 1.0);
		float crest_t = clamp((v_wave_height + 0.35) * 1.35, 0.0, 1.0);
		float crest_mod = mix(1.0, mix(0.66, 1.30, crest_t), underwater_light_facet_contrast);
		float noise_mod = mix(1.0, 0.48 + 0.92 * surf_noise, underwater_light_noise_strength);

		for (int i = 0; i < active_lights; i++) {
			vec3 light_pos = water_light_pos_range[i].xyz;
			float light_range = max(water_light_pos_range[i].w, 0.1);
			vec3 spot_dir = safe_normalize(water_light_dir_type[i].xyz, vec3(0.0, -1.0, 0.0));
			int light_type = int(water_light_dir_type[i].w + 0.5);
			float pen_depth = max(water_light_refract_depth[i].w, 1.0);
			float depth_curve = max(water_light_angles_curve[i].z, 0.25);
			vec3 light_col = water_light_color_energy[i].rgb;
			float intensity = max(water_light_color_energy[i].a, 0.0);
			vec3 entry_pt = water_light_entry_radius[i].xyz;
			float entry_r = max(water_light_entry_radius[i].w, 1.0);
			if (intensity <= 0.001) {
				continue;
			}

			float depth_atten = exp(-clamp(cam_depth / max(pen_depth * 0.72, 1.0), 0.0, 6.0) * depth_curve);
			depth_atten *= exp(-dist_cam_surf / max(pen_depth * 1.45, 2.0));
			if (depth_atten <= 0.001) {
				continue;
			}

			vec3 to_surf = v_world_pos - light_pos;
			float air_dist = length(to_surf);
			vec3 air_dir = to_surf / max(air_dist, 0.0001);
			vec3 wave_perturb = vec3(
				normal_tilt.x * underwater_light_wave_warp + noise_vec.x * underwater_light_noise_strength * 0.28,
				(clamp(v_wave_height, -0.5, 0.5) * 0.35 + noise_signed * 0.18) * underwater_light_wave_warp,
				normal_tilt.y * underwater_light_wave_warp + noise_vec.y * underwater_light_noise_strength * 0.28
			);
			vec3 warped_air_dir = safe_normalize(air_dir + wave_perturb, air_dir);
			float cone_patch = 1.0;
			if (light_type == 0) {
				float cos_outer = water_light_angles_curve[i].x;
				float cos_inner = max(water_light_angles_curve[i].y, cos_outer + 0.005);
				float edge_jitter = (noise_signed * 0.055 * underwater_light_noise_strength) + (clamp(v_wave_height, -0.5, 0.5) * 0.045 * underwater_light_wave_warp);
				cone_patch = smoothstep(cos_outer - 0.05 + edge_jitter, cos_inner + edge_jitter * 0.5, dot(warped_air_dir, spot_dir));
			}
			float air_atten = light_type == 2 ? 1.0 : pow(clamp(1.0 - air_dist / light_range, 0.0, 1.0), 1.15);
			float entry_patch = cone_patch * air_atten;

			vec3 surf_to_light = safe_normalize(light_pos - v_world_pos, vec3(0.0, 1.0, 0.0));
			vec3 warped_cam_to_surf = safe_normalize(cam_to_surf + wave_perturb * 0.55, cam_to_surf);
			float align = max(dot(warped_cam_to_surf, surf_to_light), 0.0);
			float origin_core = pow(align, 14.0) * 1.45 + pow(align, 4.0) * 0.35;

			vec2 halo_offset = (v_world_pos.xz - entry_pt.xz)
				+ normal_tilt * (entry_r * 0.45 * underwater_light_wave_warp)
				+ noise_vec * (entry_r * 0.32 * underwater_light_noise_strength);
			float entry_dist = length(halo_offset);
			float entry_halo = exp(-(entry_dist * entry_dist) / max(entry_r * entry_r * 1.6, 1.0));

			float ndotl_uw = clamp(abs(dot(world_normal, surf_to_light)), 0.0, 1.0);
			vec3 half_uw = safe_normalize(surf_to_light - cam_to_surf, vec3(0.0, -1.0, 0.0));
			float facet_glint = pow(clamp(abs(dot(world_normal, half_uw)), 0.0, 1.0), 10.0) * 0.55;
			float facet_base = mix(0.65 + 0.55 * ndotl_uw, 0.24 + 1.08 * pow(ndotl_uw, 1.85) + facet_glint, underwater_light_facet_contrast);
			float facet_shimmer = facet_base * crest_mod * noise_mod;

			float uw_contrib = (entry_patch * 0.72 + max(entry_patch, entry_halo * 0.65) * origin_core) * facet_shimmer * depth_atten * intensity * underwater_origin_intensity;
			vec3 tinted_col = mix(light_col, light_col * underwater_light_tint, clamp(cam_depth / pen_depth, 0.0, 1.0) * 0.65);
			uw_emission += tinted_col * uw_contrib;
		}
	}

	// 2B) Submerso: janela direcional/Snell do astro do momento com decaimento rápido por profundidade.
	// Separado de WaterLightInfluence (FarolLight) para não tingir nem multiplicar origin_core/entry_patch.
	float celestial_depth_decay = exp(-cam_depth * 0.145) * (1.0 - smoothstep(14.0, 28.0, cam_depth));
	if (underwater_view > 0.005 && celestial_depth_decay > 0.001) {
		vec3 uw_cam_to_surf = safe_normalize(v_world_pos - cam_pos, vec3(0.0, 1.0, 0.0));
		float uw_dist_cam_surf = length(v_world_pos - cam_pos);
		float uw_dist_atten = exp(-uw_dist_cam_surf * 0.038);
		vec3 warped_look_up = safe_normalize(
			uw_cam_to_surf + vec3(world_normal.x, 0.0, world_normal.z) * 0.28,
			uw_cam_to_surf
		);
		float snell_window = smoothstep(0.42, 0.76, clamp(warped_look_up.y, 0.0, 1.0));
		float facet_relief = clamp(abs(world_normal.y) * 0.65 + height_factor * 0.35, 0.0, 1.0);
		vec3 uw_celestial_emission = vec3(0.0);

		if (sol_int > 0.001 && s_dir.y > 0.0) {
			vec3 s_refr_down = refract(-s_dir, vec3(0.0, 1.0, 0.0), 0.75);
			vec3 s_uw_dir = safe_normalize(-s_refr_down, vec3(0.0, 1.0, 0.0));
			float s_uw_align = clamp(dot(warped_look_up, s_uw_dir), 0.0, 1.0);
			float s_uw_core = pow(max(s_uw_align, 0.0), 16.0) * 0.95 + pow(max(s_uw_align, 0.0), 4.0) * 0.32;
			float s_uw_win = snell_window * (0.14 + 0.16 * facet_relief);
			vec3 uw_sol_col = mix(
				surface_solar_horizon_color,
				surface_solar_color,
				clamp(s_uw_align * 0.85 + 0.15, 0.0, 1.0)
			);
			uw_celestial_emission += uw_sol_col * (s_uw_core * (0.65 + 0.55 * facet_relief) + s_uw_win) * sol_int * celestial_depth_decay * uw_dist_atten;
		}

		if (moon_int > 0.001 && m_dir.y > 0.0) {
			vec3 m_refr_down = refract(-m_dir, vec3(0.0, 1.0, 0.0), 0.75);
			vec3 m_uw_dir = safe_normalize(-m_refr_down, vec3(0.0, 1.0, 0.0));
			float m_uw_align = clamp(dot(warped_look_up, m_uw_dir), 0.0, 1.0);
			float m_uw_core = pow(max(m_uw_align, 0.0), 18.0) * 0.75 + pow(max(m_uw_align, 0.0), 4.0) * 0.22;
			float m_uw_win = snell_window * (0.08 + 0.10 * facet_relief);
			uw_celestial_emission += surface_moon_color * (m_uw_core * (0.65 + 0.55 * facet_relief) + m_uw_win) * moon_int * celestial_depth_decay * uw_dist_atten;
		}

		uw_emission += uw_celestial_emission;
	}

	ALBEDO = mix(surface_albedo, uw_albedo, underwater_view);
	EMISSION = mix(surface_emission, uw_emission, underwater_view);
	ROUGHNESS = mix(0.22, 0.35, underwater_view);
	SPECULAR = mix(0.55, 0.0, underwater_view);
}

void light() {
	if (camera_underwater_blend <= 0.35 && LIGHT_IS_DIRECTIONAL) {
		float ndotl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
		DIFFUSE_LIGHT += ndotl * ATTENUATION * LIGHT_COLOR / PI;
		vec3 half_vec = safe_normalize(LIGHT + VIEW, vec3(0.0, 1.0, 0.0));
		float spec = pow(max(clamp(dot(NORMAL, half_vec), 0.0, 1.0), 0.0), 42.0) * mix(0.25, 0.09, clamp(surface_rain_weight, 0.0, 1.0));
		SPECULAR_LIGHT += spec * LIGHT_COLOR * ATTENUATION;
	}
}
