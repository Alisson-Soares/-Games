shader_type canvas_item;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float time_sec = 0.0;
uniform float safe_center_radius : hint_range(0.25, 0.6) = 0.42;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	// Weight horizontal lateral edges stronger so sides stretch cleanly while keeping center crisp
	float horiz_weight = abs(centered.x) * 2.0;
	float radial_dist = length(centered * vec2(1.15, 0.85));
	float lateral_mask = smoothstep(safe_center_radius, 0.72, radial_dist);
	float side_bias = mix(0.45, 1.35, clamp(horiz_weight, 0.0, 1.0));

	float angle = atan(centered.y, centered.x);
	float ray_a = sin(angle * 36.0 + time_sec * 11.0);
	float ray_b = sin(angle * 64.0 - time_sec * 16.0);
	float radial_scroll = sin(radial_dist * 34.0 - time_sec * 24.0);
	float streak = smoothstep(0.32, 0.96, ray_a * 0.52 + ray_b * 0.34 + radial_scroll * 0.28);

	float edge_haze = lateral_mask * side_bias * (0.16 + 0.56 * streak);
	vec3 tint = mix(vec3(0.70, 0.88, 0.98), vec3(0.95, 0.99, 1.0), streak);
	float alpha = clamp(edge_haze * intensity * 0.58, 0.0, 0.52);

	COLOR = vec4(tint, alpha);
}
