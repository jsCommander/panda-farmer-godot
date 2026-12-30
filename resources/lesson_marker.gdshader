shader_type canvas_item;

uniform bool ring = false;

void fragment() {
	vec4 ink = texture(TEXTURE, UV);
	float light = smoothstep(0.25, 0.88, ink.r);
	vec3 green = mix(vec3(0.05, 0.22, 0.14), vec3(0.27, 1.0, 0.38), light);
	green = mix(green, vec3(0.88, 1.0, 0.65), smoothstep(0.68, 0.98, ink.g));
	float alpha = ink.a;
	if (ring) {
		alpha *= smoothstep(0.35, 0.37, distance(UV, vec2(0.5)));
	}
	COLOR = vec4(green, COLOR.a * alpha);
}
