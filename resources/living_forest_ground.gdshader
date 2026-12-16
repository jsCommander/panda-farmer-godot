shader_type canvas_item;

varying vec2 world_point;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float depth = smoothstep(1220.0, 1950.0, world_point.x);
	float clearing = 1.0 - smoothstep(105.0, 455.0, distance(world_point, vec2(380.0, 920.0)));
	float oak_shade = 1.0 - smoothstep(40.0, 340.0, distance(world_point, vec2(840.0, 310.0)));
	vec3 glade_light = vec3(1.09, 1.04, 0.91);
	vec3 grove_shade = vec3(0.85, 0.94, 1.01);
	vec3 tint = mix(vec3(1.0), grove_shade, depth);
	tint = mix(tint, glade_light, clearing) * (1.0 - oak_shade * 0.12);
	COLOR.rgb *= tint;
}
