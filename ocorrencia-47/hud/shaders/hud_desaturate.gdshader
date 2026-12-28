shader_type canvas_item;

uniform float desaturate_amount : hint_range(0.0, 1.0) = 0.36;
uniform vec3 tint_color : source_color = vec3(0.90, 0.92, 0.94);

void fragment() {
	vec4 tex = texture(TEXTURE, UV) * COLOR;
	float luma = dot(tex.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 desaturated = mix(tex.rgb, vec3(luma), desaturate_amount);
	COLOR = vec4(desaturated * tint_color, tex.a);
}
