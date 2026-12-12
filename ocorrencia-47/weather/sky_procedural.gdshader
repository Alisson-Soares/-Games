shader_type sky;
// Céu procedural leve com nuvens estilizadas, astro frio e suporte à transição submersa.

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
	vec3 dir = normalize(EYEDIR);
	vec3 sun_dir = LIGHT0_ENABLED ? normalize(LIGHT0_DIRECTION) : normalize(vec3(0.4, 0.6, -0.5));

	// 1. Gradiente vertical frio céu <-> horizonte <-> fundo abaixo do horizonte.
	vec3 sky_col;
	if (dir.y >= 0.0) {
		float sky_t = pow(clamp(dir.y, 0.0, 1.0), 0.55);
		sky_col = mix(sky_horizon_color.rgb, sky_top_color.rgb, sky_t);
	} else {
		float gnd_t = pow(clamp(-dir.y, 0.0, 1.0), 0.65);
		sky_col = mix(sky_horizon_color.rgb, ground_bottom_color.rgb, gnd_t);
	}

	// 2. Astro discreto (sol pálido ou lua fria) com halo suave atrás das nuvens.
	if (celestial_intensity > 0.001 && dir.y > -0.1) {
		float sun_dot = clamp(dot(dir, sun_dir), 0.0, 1.0);
		float halo = pow(sun_dot, 10.0) * 0.28;
		float disc = smoothstep(0.9965, 0.9988, sun_dot) * 0.95;
		float horizon_fade = smoothstep(-0.04, 0.16, dir.y);
		sky_col += celestial_color.rgb * (halo + disc) * celestial_intensity * horizon_fade;
	}

	// 3. Estrelas esparsas para o estado Noite.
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
			star_mask = (1.0 - smoothstep(0.06, 0.24, d)) * smoothstep(0.08, 0.32, dir.y) * twinkle * star_intensity;
		}
	}

	// 4. Nuvens procedurais estilizadas em projeção plana no domo (3 oitavas, sem ray marching).
	if (dir.y > 0.01 && cloud_coverage > 0.005 && cloud_density > 0.005) {
		vec2 uv = (dir.xz / (dir.y + 0.22)) * cloud_scale + TIME * cloud_speed;
		float n = fbm3(uv);
		float n_lit = fbm3(uv + sun_dir.xz * 0.16);

		float threshold = 1.0 - cloud_coverage;
		float raw_mask = smoothstep(threshold - cloud_softness, threshold + cloud_softness, n);
		float horizon_fade = smoothstep(0.02, horizon_haze_height + 0.12, dir.y);
		cloud_alpha_mask = clamp(raw_mask * cloud_density * horizon_fade, 0.0, 1.0);

		float shade = clamp(0.58 + (n - n_lit) * 2.6 + clamp(sun_dir.y, 0.0, 1.0) * 0.20, 0.0, 1.0);
		float stepped = floor(shade * cloud_steps + 0.5) / cloud_steps;
		float final_shade = mix(shade, stepped, 0.65);

		vec3 cloud_col = mix(cloud_color_shadow.rgb, cloud_color_lit.rgb, final_shade);
		sky_col += vec3(0.75, 0.84, 0.95) * star_mask * (1.0 - cloud_alpha_mask);
		sky_col = mix(sky_col, cloud_col, cloud_alpha_mask);
	} else {
		sky_col += vec3(0.75, 0.84, 0.95) * star_mask;
	}

	// 5. Faixa de névoa no horizonte para integrar céu e oceano na distância curta.
	float haze_band = 1.0 - smoothstep(0.0, max(horizon_haze_height, 0.02), abs(dir.y));
	sky_col = mix(sky_col, sky_horizon_color.rgb, haze_band * 0.85);

	// 6. Submerso: evita vazamento do céu claro através da névoa subaquática.
	sky_col = mix(sky_col, underwater_color.rgb, clamp(underwater_blend, 0.0, 1.0));

	COLOR = clamp(sky_col, vec3(0.0), vec3(1.0));
}
