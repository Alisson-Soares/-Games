shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform float remaining_ratio : hint_range(0.0, 1.0) = 1.0;
uniform vec3 rope_color : source_color = vec3(0.74, 0.72, 0.65);
uniform vec3 alert_color : source_color = vec3(0.95, 0.12, 0.10);
uniform float alert_mix : hint_range(0.0, 1.0) = 0.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.88;
uniform float emission_strength : hint_range(0.0, 0.5) = 0.0;

varying float v_rope_t;

void vertex() {
	v_rope_t = UV.x;
}

void fragment() {
	if (v_rope_t > remaining_ratio) {
		discard;
	}
	vec3 final_col = mix(rope_color, alert_color, clamp(alert_mix, 0.0, 1.0));
	ALBEDO = final_col;
	ROUGHNESS = roughness_value;
	METALLIC = 0.0;
	SPECULAR = 0.14;
	EMISSION = final_col * clamp(emission_strength, 0.0, 0.5);
}
