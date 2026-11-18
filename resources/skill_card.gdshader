shader_type canvas_item;

uniform float saturation : hint_range(0.0, 1.0) = 0.0;
uniform float brightness : hint_range(0.0, 1.0) = 0.8;

void fragment() {
	vec4 pixel = texture(TEXTURE, UV) * COLOR;
	float gray = dot(pixel.rgb, vec3(0.299, 0.587, 0.114));
	COLOR = vec4(mix(vec3(gray), pixel.rgb, saturation) * brightness, pixel.a);
}
