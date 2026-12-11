shader_type canvas_item;

uniform float reveal : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 artwork = COLOR;
	vec3 shadow = vec3(0.08, 0.11, 0.09);
	vec3 gold = vec3(1.0, 0.88, 0.47);
	vec3 lit_silhouette = mix(shadow, gold, smoothstep(0.0, 0.45, reveal));
	COLOR = vec4(mix(lit_silhouette, artwork.rgb, smoothstep(0.4, 1.0, reveal)), artwork.a);
}
