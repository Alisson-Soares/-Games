shader_type canvas_item;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 vignette_color : source_color = vec4(0.01, 0.015, 0.025, 1.0);

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered) * 1.41421356;
	float edge = smoothstep(0.35, 0.98, dist);
	float alpha = clamp(edge * intensity * 0.92, 0.0, 1.0);
	COLOR = vec4(vignette_color.rgb, vignette_color.a * alpha);
}
