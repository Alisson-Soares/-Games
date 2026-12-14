shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Shader low-poly facetado para ilhas costeiras e fundo do mar dos 3 biomas (Ocorrência 47).

uniform vec4 color_land_top : source_color = vec4(0.19, 0.22, 0.20, 1.0);
uniform vec4 color_land_cliff : source_color = vec4(0.14, 0.16, 0.18, 1.0);
uniform vec4 color_shore_wet : source_color = vec4(0.11, 0.13, 0.14, 1.0);
uniform vec4 color_shallow : source_color = vec4(0.30, 0.32, 0.29, 1.0);
uniform vec4 color_shallow_deep : source_color = vec4(0.17, 0.23, 0.24, 1.0);
uniform vec4 color_oceanic : source_color = vec4(0.10, 0.15, 0.20, 1.0);
uniform vec4 color_oceanic_deep : source_color = vec4(0.055, 0.085, 0.13, 1.0);
uniform vec4 color_abyssal : source_color = vec4(0.025, 0.038, 0.058, 1.0);
uniform vec4 color_abyssal_core : source_color = vec4(0.008, 0.012, 0.022, 1.0);
uniform vec4 color_seabed_rock : source_color = vec4(0.09, 0.11, 0.13, 1.0);

uniform float slope_rock_threshold : hint_range(0.0, 1.0) = 0.72;
uniform float slope_rock_blend : hint_range(0.02, 0.4) = 0.14;
uniform float facet_variation : hint_range(0.0, 0.25) = 0.06;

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
uniform float seabed_water_light_boost : hint_range(0.0, 4.0) = 1.65;

varying vec3 v_world_pos;
varying vec4 v_biome;

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float l = length(v);
	return l > 0.0001 ? (v / l) : fallback;
}

float eval_seabed_water_light(int idx, vec3 world_pos, vec3 world_normal) {
	vec3 light_pos = water_light_pos_range[idx].xyz;
	float light_range = max(water_light_pos_range[idx].w, 0.1);
	vec3 spot_dir = safe_normalize(water_light_dir_type[idx].xyz, vec3(0.0, -1.0, 0.0));
	int light_type = int(water_light_dir_type[idx].w + 0.5);
	vec3 refract_dir = safe_normalize(water_light_refract_depth[idx].xyz, vec3(0.0, -1.0, 0.0));
	float pen_depth = max(water_light_refract_depth[idx].w, 0.5);
	float cos_outer = water_light_angles_curve[idx].x;
	float cos_inner = max(water_light_angles_curve[idx].y, cos_outer + 0.005);
	float depth_curve = max(water_light_angles_curve[idx].z, 0.25);
	float intensity = max(water_light_color_energy[idx].a, 0.0);
	if (intensity <= 0.001) {
		return 0.0;
	}

	if (light_pos.y >= water_level_y) {
		float depth = max(water_level_y - world_pos.y, 0.0);
		float dy_ref = max(-refract_dir.y, 0.14);
		float t_water = depth / dy_ref;
		if (t_water >= pen_depth) {
			return 0.0;
		}
		vec3 surface_hit = world_pos - refract_dir * t_water;
		vec3 to_hit = surface_hit - light_pos;
		float air_dist = length(to_hit);
		if (air_dist >= light_range) {
			return 0.0;
		}
		float cone = 1.0;
		if (light_type == 0) {
			vec3 hit_dir = to_hit / max(air_dist, 0.0001);
			float spread_pad = clamp(t_water / pen_depth, 0.0, 1.0) * 0.05;
			cone = smoothstep(cos_outer - spread_pad, cos_inner, dot(hit_dir, spot_dir));
		}
		float air_atten = light_type == 2 ? 1.0 : pow(clamp(1.0 - air_dist / light_range, 0.0, 1.0), 1.15);
		float depth_ratio = clamp(t_water / pen_depth, 0.0, 1.0);
		float water_atten = exp(-depth_ratio * 2.1 * depth_curve) * (1.0 - smoothstep(0.6, 1.0, depth_ratio));
		float ndotl = mix(0.35, 1.0, clamp(dot(world_normal, -refract_dir), 0.0, 1.0));
		return cone * air_atten * water_atten * ndotl * intensity;
	}

	vec3 to_p = world_pos - light_pos;
	float dist = length(to_p);
	float eff_range = min(light_range, pen_depth);
	if (dist >= eff_range) {
		return 0.0;
	}
	vec3 dir_p = to_p / max(dist, 0.0001);
	float cone_sub = 1.0;
	if (light_type == 0) {
		cone_sub = smoothstep(cos_outer, cos_inner, dot(dir_p, spot_dir));
	}
	float dist_atten = pow(clamp(1.0 - dist / eff_range, 0.0, 1.0), depth_curve * 1.4);
	float ndotl_sub = mix(0.35, 1.0, clamp(dot(world_normal, -dir_p), 0.0, 1.0));
	return cone_sub * dist_atten * ndotl_sub * intensity;
}

float facet_hash(vec2 p) {
	vec2 q = fract(p * vec2(127.1, 311.7));
	q += dot(q, q + 34.23);
	return fract(q.x * q.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_biome = COLOR;
}

void fragment() {
	vec3 flat_normal = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(flat_normal, VIEW) < 0.0) {
		flat_normal = -flat_normal;
	}
	NORMAL = flat_normal;

	vec3 world_tri_n = normalize(cross(dFdx(v_world_pos), dFdy(v_world_pos)));
	float up_align = abs(world_tri_n.y);
	float slope_t = 1.0 - smoothstep(
		slope_rock_threshold - slope_rock_blend,
		slope_rock_threshold + slope_rock_blend,
		up_align
	);

	float wy = v_world_pos.y;
	float depth = max(-wy, 0.0);

	vec3 shallow_col = mix(color_shallow.rgb, color_shallow_deep.rgb, clamp(depth / 15.0, 0.0, 1.0));
	vec3 oceanic_col = mix(color_oceanic.rgb, color_oceanic_deep.rgb, clamp((depth - 15.0) / 35.0, 0.0, 1.0));
	vec3 abyssal_col = mix(color_abyssal.rgb, color_abyssal_core.rgb, clamp((depth - 50.0) / 75.0, 0.0, 1.0));

	float w_sum = max(v_biome.r + v_biome.g + v_biome.b, 0.0001);
	vec3 seabed_col = (
		shallow_col * v_biome.r
		+ oceanic_col * v_biome.g
		+ abyssal_col * v_biome.b
	) / w_sum;

	// Taludes e paredes de cânions/ravinas recebem tom rochoso frio.
	seabed_col = mix(seabed_col, color_seabed_rock.rgb, slope_t * 0.72);

	vec3 land_col = mix(color_land_top.rgb, color_land_cliff.rgb, slope_t);
	float wet_band = smoothstep(-0.6, 0.15, wy) * (1.0 - smoothstep(0.35, 1.4, wy));
	land_col = mix(land_col, color_shore_wet.rgb, wet_band * 0.85);

	float land_weight = clamp(v_biome.a, 0.0, 1.0);
	vec3 base_col = mix(seabed_col, land_col, land_weight);

	// Variação sutil por faceta low-poly sem quebrar a leitura fria.
	float tone = (facet_hash(floor(v_world_pos.xz * 0.5)) - 0.5) * 2.0 * facet_variation;
	base_col *= (1.0 + tone);

	// Atenuação luminosa por profundidade: rasas (0-15m), oceânicas (15-50m), abissais (50-125m).
	if (depth > 0.0) {
		float atten = 1.0;
		if (depth <= 15.0) {
			atten = mix(1.0, 0.72, depth / 15.0);
		} else if (depth <= 50.0) {
			atten = mix(0.72, 0.34, (depth - 15.0) / 35.0);
		} else {
			atten = mix(0.34, 0.07, clamp((depth - 50.0) / 75.0, 0.0, 1.0));
		}
		base_col *= mix(atten, 1.0, land_weight * 0.5);
	}

	vec3 final_albedo = clamp(base_col, vec3(0.0), vec3(1.0));
	ALBEDO = final_albedo;
	ROUGHNESS = 0.94;

	vec3 world_normal = safe_normalize((INV_VIEW_MATRIX * vec4(flat_normal, 0.0)).xyz, vec3(0.0, 1.0, 0.0));
	vec3 seabed_emission = vec3(0.0);
	if (wy < water_level_y && camera_underwater_blend > 0.01 && water_light_count > 0) {
		int active_lights = min(water_light_count, MAX_WATER_LIGHTS);
		vec3 light_accum = vec3(0.0);
		for (int i = 0; i < active_lights; i++) {
			float contrib = eval_seabed_water_light(i, v_world_pos, world_normal);
			if (contrib > 0.001) {
				light_accum += water_light_color_energy[i].rgb * contrib;
			}
		}
		seabed_emission = final_albedo * light_accum * seabed_water_light_boost * camera_underwater_blend;
	}
	EMISSION = seabed_emission;
}

void light() {
	float land_mask = smoothstep(water_level_y - 0.15, water_level_y + 0.25, v_world_pos.y);
	if (land_mask > 0.001) {
		float ndotl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
		DIFFUSE_LIGHT += ndotl * ATTENUATION * LIGHT_COLOR * (land_mask / PI);
	}
}
