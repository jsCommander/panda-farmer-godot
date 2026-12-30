shader_type canvas_item;

uniform float reveal_progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 reveal_color : source_color = vec4(1.0, 0.82, 0.36, 1.0);

void fragment() {
	vec4 art = texture(TEXTURE, UV, -0.65);
	float radius = length((UV - vec2(0.5)) * vec2(1.0, 0.85));
	float front = reveal_progress * 0.86 - 0.08;
	float revealed = 1.0 - smoothstep(front - 0.045, front + 0.045, radius);
	float edge = (1.0 - smoothstep(0.0, 0.075, abs(radius - front)))
		* smoothstep(0.0, 0.12, reveal_progress)
		* (1.0 - smoothstep(0.78, 1.0, reveal_progress));
	float light = dot(art.rgb, vec3(0.3, 0.59, 0.11));
	vec3 locked = mix(vec3(0.08, 0.22, 0.29), vec3(0.69, 0.83, 0.84), light);
	locked = mix(locked, art.rgb, 0.42);
	vec3 ink = mix(locked, art.rgb, revealed);
	ink = mix(ink, reveal_color.rgb, edge * 0.9);
	COLOR = vec4(ink, art.a);
}
