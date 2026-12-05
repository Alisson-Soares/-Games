shader_type canvas_item;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
uniform float safe_center_radius : hint_range(0.15, 0.55) = 0.34;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered * vec2(1.15, 1.0));

	float inner = max(safe_center_radius, 0.15);
	float outer = mix(0.84, inner + 0.16, intensity);
	float tunnel = smoothstep(inner, outer, dist);

	vec3 edge_tint = mix(vec3(0.03, 0.01, 0.02), vec3(0.24, 0.02, 0.03), pulse * 0.65);
	float alpha = tunnel * intensity * (0.76 + 0.18 * pulse);
	COLOR = vec4(edge_tint, clamp(alpha, 0.0, 0.94));
}
