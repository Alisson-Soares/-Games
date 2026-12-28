shader_type sky;
// Céu procedural estilizado com gradiente solar ("Sol de Sangue" -> frio),
// clarificador em espaço 3D acima do sol, clamp de crepúsculo, nuvens determinísticas e suporte submerso.

uniform vec4 sky_top_color : source_color = vec4(0.24, 0.34, 0.43, 1.0);
uniform vec4 sky_horizon_color : source_color = vec4(0.46, 0.54, 0.59, 1.0);
uniform vec4 ground_bottom_color : source_color = vec4(0.10, 0.16, 0.21, 1.0);

uniform vec4 cloud_color_lit : source_color = vec4(0.76, 0.81, 0.84, 1.0);
uniform vec4 cloud_color_shadow : source_color = vec4(0.36, 0.43, 0.49, 1.0);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.44;
uniform float cloud_density : hint_range(0.0, 1.0) = 0.78;
uniform float cloud_softness : hint_range(0.02, 0.4) = 0.11;
uniform float cloud_scale : hint_range(0.4, 5.0) = 1.6;
uniform vec2 cloud_speed = vec2(0.012, 0.005);
uniform float cloud_steps : hint_range(1.0, 6.0) = 3.0;

uniform vec4 celestial_color : source_color = vec4(0.92, 0.94, 0.90, 1.0);
uniform float celestial_intensity : hint_range(0.0, 2.0) = 0.55;
uniform float star_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float horizon_haze_height : hint_range(0.05, 0.6) = 0.20;

uniform float underwater_blend : hint_range(0.0, 1.0) = 0.0;
uniform vec4 underwater_color : source_color = vec4(0.03, 0.08, 0.11, 1.0);

// Etapa 2/3: direção real do sol (NÃO invertida à noite), paleta solar e teto de energia do crepúsculo.
uniform vec3 sun_dir = vec3(0.0, 0.5, -0.866);
uniform vec3 moon_dir = vec3(0.0, 0.5, 0.866);
uniform vec4 core_color : source_color = vec4(0.92, 0.95, 1.0, 1.0);
uniform vec4 horizon_tint : source_color = vec4(0.32, 0.14, 0.18, 1.0);
uniform vec4 upper_lift_color : source_color = vec4(0.96, 0.88, 0.90, 1.0);
uniform vec4 cloud_tint_min : source_color = vec4(0.45, 0.24, 0.28, 1.0);
uniform vec4 cloud_tint_max : source_color = vec4(0.78, 0.62, 0.66, 1.0);
uniform float sunset_weight : hint_range(0.0, 1.0) = 0.0;
uniform float rain_weight : hint_range(0.0, 1.0) = 0.0;
uniform float horizon_energy : hint_range(0.0, 2.0) = 1.0;

// Etapa 5: eventos raros (Eclipse Solar Total e Lua de Sangue).
uniform float solar_eclipse_weight : hint_range(0.0, 1.0) = 0.0;
uniform float blood_moon_weight : hint_range(0.0, 1.0) = 0.0;
uniform vec4 solar_eclipse_corona_color : source_color = vec4(0.76, 0.84, 0.94, 1.0);
uniform vec4 blood_moon_color : source_color = vec4(0.58, 0.26, 0.22, 1.0);
uniform vec4 blood_moon_halo_color : source_color = vec4(0.30, 0.13, 0.12, 1.0);

// Extra: textura da Lua e distinção visual Sol x Lua.
uniform sampler2D moon_texture : source_color, hint_default_white, filter_linear_mipmap, repeat_disable;
uniform float moon_disk_radius : hint_range(0.01, 0.25) = 0.062;
uniform vec4 moon_tint_color : source_color = vec4(0.84, 0.88, 0.94, 1.0);
uniform float moon_texture_strength : hint_range(0.0, 1.0) = 1.0;

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float len_sq = dot(v, v);
	if (len_sq > 1e-8) {
		return v * inversesqrt(len_sq);
	}
	return fallback;
}

float hash21(vec2 p) {
	vec2 q = fract(p * vec2(123.34, 456.21));
	q += dot(q, q + 45.32);
	return fract(q.x * q.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm3(vec2 p) {
	float v = 0.0;
	float amp = 0.54;
	vec2 shift = vec2(37.2, 19.7);
	for (int i = 0; i < 3; i++) {
		v += amp * vnoise(p);
		p = p * 2.03 + shift;
		amp *= 0.48;
	}
	return v;
}

void sky() {
	vec3 dir = safe_normalize(EYEDIR, vec3(0.0, 1.0, 0.0));
	// Separação explícita e contínua: s_dir é a direção real do sol; m_dir vem da órbita lunar independente.
	vec3 s_dir = safe_normalize(sun_dir, vec3(0.0, 0.5, -0.866));
	vec3 m_dir = safe_normalize(moon_dir, vec3(0.0, 0.5, 0.866));

	float solar_influence = smoothstep(-0.18, 0.04, s_dir.y);
	float sun_above = smoothstep(-0.08, 0.06, s_dir.y);
	float rain_w = clamp(rain_weight, 0.0, 1.0);
	float moon_above = smoothstep(0.0, 0.08, m_dir.y);
	float night_moon_t = 1.0 - smoothstep(-0.08, 0.06, s_dir.y);
	float twilight_moon_t = 1.0 - smoothstep(0.05, 0.55, s_dir.y);
	float day_moon_presence = mix(0.24, 0.46, twilight_moon_t) * (1.0 - rain_w * 0.85);
	float moon_presence = mix(day_moon_presence, 1.0, night_moon_t) * moon_above;
	float eclipse_w = clamp(solar_eclipse_weight, 0.0, 1.0) * smoothstep(0.0, 0.04, s_dir.y);
	float blood_w = clamp(blood_moon_weight, 0.0, 1.0) * night_moon_t * moon_above;
	float clear_factor = 1.0 - rain_w * 0.80;
	float h_energy = clamp(horizon_energy, 0.0, 2.0);
	float twilight_h_factor = clamp(h_energy, 0.0, 1.0);
	float sw = clamp(sunset_weight, 0.0, 1.0) * solar_influence;
	float sw_eff = sw * clear_factor;

	float sun_dot = clamp(dot(dir, s_dir), -1.0, 1.0);
	float sun_pos_dot = clamp(sun_dot, 0.0, 1.0);

	// 1. Gradiente vertical base céu <-> horizonte <-> fundo abaixo do horizonte.
	vec3 sky_col;
	if (dir.y >= 0.0) {
		float sky_t = pow(max(clamp(dir.y, 0.0, 1.0), 0.0), 0.55);
		sky_col = mix(sky_horizon_color.rgb, sky_top_color.rgb, sky_t);
		// Na penumbra, fecha o zênite mais cedo em ameixa/ardósia/índigo escuro.
		float zenith_close_t = pow(max(clamp(dir.y, 0.0, 1.0), 0.0), 0.45);
		vec3 sunset_zenith = vec3(0.048, 0.045, 0.080);
		sky_col = mix(sky_col, sunset_zenith, clamp(zenith_close_t * sw_eff * 0.85, 0.0, 0.92));
		if (eclipse_w > 0.001) {
			vec3 eclipse_sky = mix(vec3(0.045, 0.058, 0.080), vec3(0.010, 0.013, 0.022), sky_t);
			sky_col = mix(sky_col, eclipse_sky, eclipse_w * 0.92);
		}
		if (blood_w > 0.001) {
			vec3 blood_sky = mix(vec3(0.095, 0.048, 0.052), vec3(0.026, 0.014, 0.018), sky_t);
			sky_col = mix(sky_col, blood_sky, blood_w * 0.80);
		}
	} else {
		float gnd_t = pow(max(clamp(-dir.y, 0.0, 1.0), 0.0), 0.65);
		sky_col = mix(sky_horizon_color.rgb, ground_bottom_color.rgb, gnd_t);
		if (eclipse_w > 0.001) {
			sky_col = mix(sky_col, vec3(0.008, 0.011, 0.018), eclipse_w * 0.90);
		}
		if (blood_w > 0.001) {
			sky_col = mix(sky_col, vec3(0.020, 0.011, 0.014), blood_w * 0.72);
		}
	}

	// 2. Gradiente solar contido na faixa baixa do horizonte (horizon_tint) até o sol (core_color).
	float dir_xz_len_sq = dot(dir.xz, dir.xz);
	float sun_xz_len_sq = dot(s_dir.xz, s_dir.xz);
	float raw_azim = 0.0;
	if (dir_xz_len_sq > 1e-6 && sun_xz_len_sq > 1e-6) {
		vec2 dir_xz = dir.xz * inversesqrt(dir_xz_len_sq);
		vec2 sun_xz = s_dir.xz * inversesqrt(sun_xz_len_sq);
		raw_azim = clamp(dot(dir_xz, sun_xz), -1.0, 1.0) * 0.5 + 0.5;
	}
	float zenith_azim_fade = 1.0 - smoothstep(0.75, 0.995, dir.y);
	float azim_align = pow(max(raw_azim, 0.0), 1.6) * zenith_azim_fade;

	float horizon_band = (1.0 - smoothstep(0.0, 0.34, max(dir.y, 0.0))) * smoothstep(-0.18, 0.02, dir.y);
	float sun_elev = max(s_dir.y, 0.08);
	float toward_sun_height = clamp(max(dir.y, 0.0) / (sun_elev + 0.14), 0.0, 1.0);
	float sun_prox = pow(max(sun_pos_dot, 0.0), 3.0);
	float core_mix = smoothstep(0.0, 1.0, clamp(max(sun_prox, toward_sun_height * azim_align * 0.65), 0.0, 1.0));
	vec3 solar_band_col = mix(horizon_tint.rgb, core_color.rgb, core_mix) * min(h_energy, 1.35);

	float sunset_band_strength = horizon_band * mix(0.45, 0.92, azim_align) * sw_eff * twilight_h_factor;
	float day_band_strength = horizon_band * mix(0.14, 0.30, azim_align) * solar_influence * clear_factor * (1.0 - clamp(sunset_weight, 0.0, 1.0)) * twilight_h_factor;
	float eclipse_dim = 1.0 - eclipse_w * 0.92;
	sky_col = mix(sky_col, solar_band_col, clamp((sunset_band_strength + day_band_strength) * eclipse_dim, 0.0, 0.95));

	// 3. Clarificador (upper_lift_color): lóbulo em arco/cesta acima do sol em espaço 3D de direção.
	if (solar_influence > 0.001 && twilight_h_factor > 0.001 && dir.y > 0.0) {
		vec3 sun_right = safe_normalize(cross(vec3(0.0, 1.0, 0.0), s_dir), vec3(1.0, 0.0, 0.0));
		vec3 sun_up = safe_normalize(cross(s_dir, sun_right), vec3(0.0, 1.0, 0.0));
		float u_horiz = clamp(dot(dir, sun_right), -1.0, 1.0);
		float u_vert = clamp(dot(dir, sun_up), -1.0, 1.0);

		float front_mask = smoothstep(0.15, 0.65, sun_dot);
		float arc_offset = 0.16 + 0.12 * (u_horiz * u_horiz);
		float vert_delta = (u_vert - arc_offset) / 0.18;
		float vert_band = smoothstep(0.0, 0.12, u_vert) * exp(-(vert_delta * vert_delta));
		float horiz_arc = 1.0 - smoothstep(0.08, 0.58, abs(u_horiz));
		float lift_bounds = smoothstep(0.0, 0.08, dir.y) * (1.0 - smoothstep(0.72, 0.98, dir.y));
		float lift_strength = mix(0.18, 0.52, clamp(sunset_weight, 0.0, 1.0)) * solar_influence * twilight_h_factor * mix(1.0, 0.18, rain_w) * eclipse_dim;
		float lift_mask = clamp(vert_band * horiz_arc * front_mask * lift_bounds * lift_strength, 0.0, 0.65);
		sky_col = mix(sky_col, upper_lift_color.rgb, lift_mask);
	}

	// 4. Astros atrás das nuvens (Sol ancorado em s_dir; Lua ancorada em m_dir = -s_dir).
	float sun_disc_vis = smoothstep(-0.02, 0.04, s_dir.y) * smoothstep(-0.02, 0.06, dir.y);
	if (sun_disc_vis > 0.001 && celestial_intensity > 0.001) {
		float sun_rain_fade = mix(1.0, 0.08, rain_w);
		float sun_eclipse_fade = 1.0 - eclipse_w * 0.96;
		float sun_halo = pow(max(sun_pos_dot, 0.0), 14.0) * 0.30 + pow(max(sun_pos_dot, 0.0), 48.0) * 0.24;
		float sun_disc = smoothstep(0.9962, 0.9986, sun_pos_dot) * 0.95;
		vec3 disc_col = mix(core_color.rgb, vec3(0.98, 0.96, 0.97), 0.35);
		sky_col += (core_color.rgb * sun_halo + disc_col * sun_disc) * celestial_intensity * sun_disc_vis * sun_rain_fade * sun_eclipse_fade;
	}

	if (eclipse_w > 0.001 && sun_disc_vis > 0.001) {
		float occulter = smoothstep(0.9966, 0.9985, sun_pos_dot);
		float corona_ring = smoothstep(0.9915, 0.9968, sun_pos_dot) * (1.0 - smoothstep(0.9970, 0.9988, sun_pos_dot));
		float corona_glow = pow(max(sun_pos_dot, 0.0), 44.0) * 0.36 * (1.0 - occulter);
		sky_col = mix(sky_col, vec3(0.006, 0.008, 0.014), occulter * eclipse_w * sun_disc_vis);
		sky_col += solar_eclipse_corona_color.rgb * (corona_ring * 1.85 + corona_glow) * eclipse_w * sun_disc_vis * mix(1.0, 0.14, rain_w);
	}

	float moon_occlude_mask = 0.0;
	float moon_disc_vis_cloud = 0.0;
	if (moon_presence > 0.001 && dir.y > -0.1) {
		float moon_raw_dot = clamp(dot(dir, m_dir), -1.0, 1.0);
		if (moon_raw_dot > 0.0) {
			vec3 moon_ref_up = abs(m_dir.y) > 0.98 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
			vec3 moon_right = safe_normalize(cross(moon_ref_up, m_dir), vec3(1.0, 0.0, 0.0));
			vec3 moon_up = safe_normalize(cross(m_dir, moon_right), vec3(0.0, 1.0, 0.0));

			vec2 moon_local = vec2(clamp(dot(dir, moon_right), -1.0, 1.0), -clamp(dot(dir, moon_up), -1.0, 1.0));
			float moon_rad = max(moon_disk_radius, 0.005);
			float moon_uv_scale = max(moon_rad / 0.82, 0.0001);
			vec2 moon_uv = (moon_local / moon_uv_scale) * 0.5 + 0.5;

			float moon_local_r = length(moon_local) / moon_rad;
			float moon_analytic_mask = 1.0 - smoothstep(0.95, 1.01, moon_local_r);
			float moon_in_bounds = step(0.0, moon_uv.x) * step(moon_uv.x, 1.0) * step(0.0, moon_uv.y) * step(moon_uv.y, 1.0);
			vec4 moon_tex = texture(moon_texture, clamp(moon_uv, vec2(0.0), vec2(1.0)));
			float moon_disc_mask = moon_analytic_mask * moon_in_bounds * moon_tex.a;

			// Desfaz a linearização dupla de fonte sRGB para manter mares e crateras nítidos sob AgX.
			float moon_luma_lin = clamp(dot(moon_tex.rgb, vec3(0.333333)), 0.0, 1.0);
			float moon_luma = pow(max(moon_luma_lin, 0.0), 0.4545);
			float moon_detail = mix(0.88, clamp(moon_luma, 0.34, 1.0), clamp(moon_texture_strength, 0.0, 1.0));

			float sun_moon_dot = clamp(dot(s_dir, m_dir), -1.0, 1.0);
			float eclipse_sil_t = clamp(max(eclipse_w, smoothstep(0.985, 0.996, sun_moon_dot) * sun_disc_vis), 0.0, 1.0);

			vec3 eff_moon_disc_tint = mix(moon_tint_color.rgb, blood_moon_color.rgb, blood_w);
			vec3 eff_moon_halo_col = mix(moon_tint_color.rgb * vec3(0.80, 0.88, 1.0), blood_moon_halo_color.rgb, blood_w);

			float night_hdr_boost = mix(2.35, 3.10, blood_w);
			float eff_hdr_boost = mix(0.85, night_hdr_boost, night_moon_t);

			float moon_dot = clamp(moon_raw_dot, 0.0, 1.0);
			float moon_halo = (pow(max(moon_dot, 0.0), 22.0) * 0.20 + pow(max(moon_dot, 0.0), 80.0) * 0.18) * (1.0 - moon_disc_mask * 0.85);
			float moon_horizon_fade = smoothstep(-0.02, 0.14, dir.y) * smoothstep(0.0, 0.08, m_dir.y);
			float moon_rain_fade = mix(1.0, 0.18, rain_w);
			float moon_atmo = moon_horizon_fade * moon_presence * moon_rain_fade;
			float moon_int_scale = mix(1.0, clamp(celestial_intensity * 1.65, 0.65, 1.25), night_moon_t);
			float moon_disc_alpha = clamp(moon_disc_mask * moon_atmo * moon_int_scale, 0.0, 1.0);
			float lit_disc_alpha = moon_disc_alpha * (1.0 - eclipse_sil_t);

			vec3 moon_surface_col = eff_moon_disc_tint * moon_detail * eff_hdr_boost;
			sky_col += eff_moon_halo_col * moon_halo * mix(0.35, 1.35, night_moon_t) * moon_atmo * (1.0 - eclipse_sil_t);
			sky_col = mix(sky_col, max(sky_col, moon_surface_col), lit_disc_alpha);
			// Silhueta escura em movimento sobrepondo o Sol na aproximação/totalidade do eclipse.
			float sil_alpha = clamp(moon_disc_mask * moon_horizon_fade * eclipse_sil_t * mix(1.0, 0.55, rain_w), 0.0, 1.0);
			sky_col = mix(sky_col, vec3(0.006, 0.008, 0.014), sil_alpha);
			moon_occlude_mask = clamp(max(lit_disc_alpha, sil_alpha), 0.0, 1.0);
			moon_disc_vis_cloud = lit_disc_alpha;
		}
	}

	// 5. Estrelas esparsas para o estado Noite.
	float cloud_alpha_mask = 0.0;
	float star_mask = 0.0;
	if (star_intensity > 0.001 && dir.y > 0.08) {
		vec2 star_uv = dir.xz / (dir.y + 0.35) * 95.0;
		vec2 cell = floor(star_uv);
		vec2 local_uv = fract(star_uv) - 0.5;
		float h = hash21(cell);
		if (h > 0.986) {
			float d = length(local_uv);
			float twinkle = 0.72 + 0.28 * sin(TIME * 1.4 + h * 120.0);
			star_mask = (1.0 - smoothstep(0.06, 0.24, d)) * smoothstep(0.08, 0.32, dir.y) * twinkle * star_intensity * mix(1.0, 0.48, blood_w) * (1.0 - moon_occlude_mask);
		}
	}

	// 6. Nuvens procedurais estilizadas (3 oitavas, sem ray marching) cruzando à frente do sol.
	if (dir.y > 0.01 && cloud_coverage > 0.005 && cloud_density > 0.005) {
		vec2 active_light_xz = mix(m_dir.xz, s_dir.xz, sun_above);
		float active_light_y = mix(max(m_dir.y, 0.0), max(s_dir.y, 0.0), sun_above);

		vec2 uv = (dir.xz / (dir.y + 0.22)) * cloud_scale + TIME * cloud_speed;
		float n = fbm3(uv);
		float n_lit = fbm3(uv + active_light_xz * 0.16);

		float threshold = 1.0 - cloud_coverage;
		float raw_mask = smoothstep(threshold - cloud_softness, threshold + cloud_softness, n);
		float horizon_fade = smoothstep(0.02, horizon_haze_height + 0.12, dir.y);
		cloud_alpha_mask = clamp(raw_mask * cloud_density * horizon_fade, 0.0, 1.0);

		float shade = clamp(0.58 + (n - n_lit) * 2.6 + clamp(active_light_y, 0.0, 1.0) * 0.20, 0.0, 1.0);
		float stepped = floor(shade * cloud_steps + 0.5) / cloud_steps;
		float final_shade = mix(shade, stepped, 0.65);

		// Tingimento determinístico e contínuo (sem ruído aleatório por frame).
		float sun_cloud_prox = pow(max(sun_pos_dot, 0.0), 2.0);
		float cloud_tone = clamp(final_shade * 0.62 + sun_cloud_prox * 0.28 + (1.0 - raw_mask) * 0.10, 0.0, 1.0);
		vec3 solar_cloud_col = mix(cloud_tint_min.rgb, cloud_tint_max.rgb, cloud_tone);
		vec3 preset_cloud_col = mix(cloud_color_shadow.rgb, cloud_color_lit.rgb, final_shade);
		float cloud_solar_blend = solar_influence * twilight_h_factor * (1.0 - rain_w * 0.72);
		vec3 cloud_col = mix(preset_cloud_col, solar_cloud_col, cloud_solar_blend);
		if (eclipse_w > 0.001) {
			vec3 eclipse_cloud_col = mix(vec3(0.032, 0.042, 0.058), vec3(0.085, 0.105, 0.132), final_shade);
			cloud_col = mix(cloud_col, eclipse_cloud_col, eclipse_w * 0.90);
		}
		if (blood_w > 0.001) {
			vec3 blood_cloud_col = mix(vec3(0.042, 0.024, 0.026), vec3(0.135, 0.072, 0.068), final_shade);
			cloud_col = mix(cloud_col, blood_cloud_col, blood_w * 0.80);
		}

		sky_col += vec3(0.75, 0.84, 0.95) * star_mask * (1.0 - cloud_alpha_mask);
		float cloud_mask_eff = cloud_alpha_mask * mix(1.0, mix(0.55, 0.96, rain_w), moon_disc_vis_cloud);
		sky_col = mix(sky_col, cloud_col, cloud_mask_eff);
	} else {
		sky_col += vec3(0.75, 0.84, 0.95) * star_mask;
	}

	// 7. Faixa de névoa no horizonte preservando horizon_tint e respeitando horizon_energy no crepúsculo.
	vec3 solar_haze_col = mix(horizon_tint.rgb, core_color.rgb, pow(max(sun_pos_dot, 0.0), 4.0) * 0.42) * min(h_energy, 1.2);
	float haze_solar_blend = mix(0.35, 0.88, clamp(sunset_weight, 0.0, 1.0)) * solar_influence * twilight_h_factor * clear_factor * eclipse_dim;
	vec3 effective_haze_col = mix(sky_horizon_color.rgb, solar_haze_col, haze_solar_blend);
	if (eclipse_w > 0.001) {
		effective_haze_col = mix(effective_haze_col, vec3(0.045, 0.058, 0.080), eclipse_w * 0.92);
	}
	if (blood_w > 0.001) {
		effective_haze_col = mix(effective_haze_col, vec3(0.11, 0.055, 0.058), blood_w * 0.82);
	}
	float haze_band = 1.0 - smoothstep(0.0, max(horizon_haze_height, 0.02), abs(dir.y));
	sky_col = mix(sky_col, effective_haze_col, haze_band * 0.85);

	// 8. Submerso: evita vazamento do céu claro através da névoa subaquática.
	sky_col = mix(sky_col, underwater_color.rgb, clamp(underwater_blend, 0.0, 1.0));

	COLOR = clamp(sky_col, vec3(0.0), vec3(6.0));
}
