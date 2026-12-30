shader_type canvas_item;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 art = texture(TEXTURE, UV);
	// Меняем холодные тона жидкости и металла, сохраняя пробку, блики и контур.
	float mask = smoothstep(0.015, 0.085, art.b - art.r) * smoothstep(0.18, 0.4, art.b);
	vec3 color = tint.rgb * art.b + vec3(art.r * 0.28);
	COLOR = vec4(mix(art.rgb, color, mask), art.a * tint.a);
}
