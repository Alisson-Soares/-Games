shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, skip_vertex_transform;
// Partículas em suspensão filtradas na GPU exclusivamente pelas luzes WaterLightInfluence.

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

uniform vec3 volume_size = vec3(28.0, 16.0, 28.0);
uniform float particle_base_size : hint_range(0.01, 0.25) = 0.055;
uniform float particle_brightness : hint_range(0.1, 4.0) = 1.25;

varying vec3 v_color;
varying float v_alpha;

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float l = length(v);
	return l > 0.0001 ? (v / l) : fallback;
}

float eval_particle_light(int idx, vec3 world_pos) {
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
		float water_atten = exp(-depth_ratio * 1.9 * depth_curve) * (1.0 - smoothstep(0.6, 1.0, depth_ratio));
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

void vertex() {
	vec3 base_pos = MODEL_MATRIX[3].xyz;
	float phase = INSTANCE_CUSTOM.r * 6.2831853;
	float drift_speed = mix(0.25, 0.65, INSTANCE_CUSTOM.g);
	float size_scale = mix(0.65, 1.55, INSTANCE_CUSTOM.b);
	float bright_var = mix(0.55, 1.15, INSTANCE_CUSTOM.a);

	vec3 drift = vec3(
		sin(TIME * drift_speed + phase) * 0.45,
		cos(TIME * drift_speed * 0.72 + phase * 1.3) * 0.22 - TIME * 0.045,
		cos(TIME * drift_speed * 0.85 + phase * 0.8) * 0.45
	);

	vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
	vec3 half_vol = volume_size * 0.5;
	vec3 raw_pos = base_pos + drift;
	vec3 wrapped_offset = mod(raw_pos - cam_pos + half_vol, volume_size) - half_vol;
	vec3 particle_world_pos = cam_pos + wrapped_offset;

	float lit_total = 0.0;
	vec3 lit_color = vec3(0.0);

	if (camera_underwater_blend > 0.01 && particle_world_pos.y < water_level_y - 0.14 && water_light_count > 0) {
		int active_lights = min(water_light_count, MAX_WATER_LIGHTS);
		for (int i = 0; i < active_lights; i++) {
			float contrib = eval_particle_light(i, particle_world_pos);
			if (contrib > 0.004) {
				lit_total += contrib;
				lit_color += water_light_color_energy[i].rgb * contrib;
			}
		}
	}

	float cam_dist = length(particle_world_pos - cam_pos);
	float near_fade = smoothstep(0.35, 1.15, cam_dist);
	float far_fade = 1.0 - smoothstep(10.0, 18.0, cam_dist);
	float surface_fade = smoothstep(water_level_y - 0.14, water_level_y - 0.55, particle_world_pos.y);

	float alpha_val = clamp(lit_total, 0.0, 1.25) * near_fade * far_fade * surface_fade * bright_var * camera_underwater_blend;

	vec4 center_view = VIEW_MATRIX * vec4(particle_world_pos, 1.0);
	if (alpha_val <= 0.008) {
		v_alpha = 0.0;
		v_color = vec3(0.0);
		VERTEX = center_view.xyz;
	} else {
		float final_size = particle_base_size * size_scale;
		center_view.xy += VERTEX.xy * final_size;
		VERTEX = center_view.xyz;
		vec3 avg_col = lit_color / max(lit_total, 0.0001);
		v_color = mix(avg_col, avg_col * vec3(0.75, 0.94, 1.0), 0.35) * particle_brightness;
		v_alpha = clamp(alpha_val * 0.72, 0.0, 0.90);
	}
}

void fragment() {
	if (v_alpha <= 0.004) {
		discard;
	}
	vec2 centered = UV * 2.0 - 1.0;
	float dist = length(centered);
	if (dist >= 1.0) {
		discard;
	}
	float soft_disc = smoothstep(1.0, 0.10, dist);
	float core = smoothstep(0.55, 0.0, dist) * 0.35;
	float mask = clamp(soft_disc + core, 0.0, 1.0);

	ALBEDO = v_color * mask * v_alpha;
	ALPHA = v_alpha * mask;
}
