shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
// Feixe volumétrico leve submerso para luzes filhas de WaterLightInfluence.

uniform vec4 light_pos_range = vec4(0.0, 2.0, 0.0, 42.0);     // xyz = pos mundo, w = range
uniform vec4 light_dir_type = vec4(0.0, -1.0, 0.0, 0.0);     // xyz = dir mundo, w = type (0=spot,1=omni,2=dir)
uniform vec4 light_refract_depth = vec4(0.0, -1.0, 0.0, 28.0); // xyz = refracted dir, w = penetration_depth
uniform vec4 light_angles_curve = vec4(0.89, 0.95, 1.35, 1.0); // x = cos_outer, y = cos_inner, z = depth_curve, w = surface_strength
uniform vec4 light_color_energy = vec4(1.0, 0.94, 0.80, 1.0);  // rgb = color, a = underwater_intensity

uniform float water_level_y = 0.0;
uniform float camera_underwater_blend = 0.0;
uniform float beam_opacity : hint_range(0.0, 1.0) = 0.24;
uniform float beam_top_radius = 2.0;
uniform float beam_bottom_radius = 12.0;
uniform float beam_length = 28.0;

varying vec3 v_world_pos;
varying vec3 v_local_pos;
varying float v_cone_t;

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float l = length(v);
	return l > 0.0001 ? (v / l) : fallback;
}

void vertex() {
	float t = clamp(UV.y, 0.0, 1.0);
	float r = mix(beam_top_radius, beam_bottom_radius, t);
	vec3 radial = vec3(VERTEX.x, 0.0, VERTEX.z);
	vec3 scaled_v = vec3(radial.x * r, VERTEX.y * beam_length, radial.z * r);

	float slope = (beam_bottom_radius - beam_top_radius) / max(beam_length, 0.1);
	vec3 adj_n = normalize(vec3(NORMAL.x, slope, NORMAL.z));
	NORMAL = adj_n;

	VERTEX = scaled_v;
	v_local_pos = scaled_v;
	v_world_pos = (MODEL_MATRIX * vec4(scaled_v, 1.0)).xyz;
	v_cone_t = t;
}

float eval_single_light_volume(vec3 world_pos) {
	vec3 light_pos = light_pos_range.xyz;
	float light_range = max(light_pos_range.w, 0.1);
	vec3 spot_dir = safe_normalize(light_dir_type.xyz, vec3(0.0, -1.0, 0.0));
	int light_type = int(light_dir_type.w + 0.5);
	vec3 refract_dir = safe_normalize(light_refract_depth.xyz, vec3(0.0, -1.0, 0.0));
	float pen_depth = max(light_refract_depth.w, 0.5);
	float cos_outer = light_angles_curve.x;
	float cos_inner = max(light_angles_curve.y, cos_outer + 0.005);
	float depth_curve = max(light_angles_curve.z, 0.25);
	float intensity = max(light_color_energy.a, 0.0);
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
			float d = dot(hit_dir, spot_dir);
			float spread_pad = clamp(t_water / pen_depth, 0.0, 1.0) * 0.05;
			cone = smoothstep(cos_outer - spread_pad, cos_inner, d);
		}
		float air_atten = pow(clamp(1.0 - air_dist / light_range, 0.0, 1.0), 1.15);
		float depth_ratio = clamp(t_water / pen_depth, 0.0, 1.0);
		float water_atten = exp(-depth_ratio * 2.1 * depth_curve) * (1.0 - smoothstep(0.55, 1.0, depth_ratio));
		return cone * air_atten * water_atten * intensity;
	}

	vec3 to_p = world_pos - light_pos;
	float dist = length(to_p);
	float eff_range = min(light_range, pen_depth);
	if (dist >= eff_range) {
		return 0.0;
	}
	float cone_sub = 1.0;
	if (light_type == 0) {
		vec3 dir_p = to_p / max(dist, 0.0001);
		cone_sub = smoothstep(cos_outer, cos_inner, dot(dir_p, spot_dir));
	}
	float dist_atten = pow(clamp(1.0 - dist / eff_range, 0.0, 1.0), depth_curve * 1.4);
	return cone_sub * dist_atten * intensity;
}

void fragment() {
	if (camera_underwater_blend <= 0.01 || v_world_pos.y > water_level_y + 0.04) {
		discard;
	}

	float vol = eval_single_light_volume(v_world_pos);
	if (vol <= 0.002) {
		discard;
	}

	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float edge_soft = pow(abs(dot(n, v)), 1.55);

	float surface_fade = smoothstep(water_level_y + 0.04, water_level_y - 0.55, v_world_pos.y);
	float length_fade = smoothstep(1.0, 0.08, v_cone_t);

	float angle_az = atan(v_local_pos.z, v_local_pos.x);
	float shaft = 0.78 + 0.22 * sin(angle_az * 6.0 + TIME * 0.45 + v_cone_t * 3.0);

	float depth_t = clamp((water_level_y - v_world_pos.y) / max(light_refract_depth.w, 1.0), 0.0, 1.0);
	vec3 base_col = light_color_energy.rgb;
	vec3 deep_tint = base_col * vec3(0.45, 0.82, 0.95);
	vec3 final_col = mix(base_col, deep_tint, depth_t * 0.75);

	float alpha_val = vol * edge_soft * surface_fade * length_fade * shaft * beam_opacity * camera_underwater_blend;
	if (alpha_val <= 0.002) {
		discard;
	}

	ALBEDO = final_col * alpha_val;
	ALPHA = clamp(alpha_val, 0.0, 0.82);
}
