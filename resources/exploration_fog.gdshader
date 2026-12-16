shader_type canvas_item;
render_mode unshaded;

uniform sampler2D explored : filter_linear, repeat_disable;
uniform vec2 map_size;
uniform vec2 focus;
uniform float radius;

float cloud_hash(vec2 tile) {
	return fract(sin(dot(tile, vec2(127.1, 311.7))) * 43758.5453);
}

float cloud_noise(vec2 position) {
	vec2 tile = floor(position);
	vec2 weight = smoothstep(vec2(0.0), vec2(1.0), fract(position));
	return mix(
		mix(cloud_hash(tile), cloud_hash(tile + vec2(1.0, 0.0)), weight.x),
		mix(cloud_hash(tile + vec2(0.0, 1.0)), cloud_hash(tile + vec2(1.0)), weight.x),
		weight.y
	);
}

void fragment() {
	vec2 point = UV * map_size;
	vec2 cloud = point / vec2(260.0, 130.0) + vec2(TIME * 0.14, -TIME * 0.06);
	vec2 wisp = point / vec2(170.0, 72.0) + vec2(-TIME * 0.09, TIME * 0.04);
	float pattern = cloud_noise(cloud + vec2(cloud_noise(wisp * 0.5)));
	float wisps = smoothstep(0.35, 0.85, cloud_noise(wisp + vec2(pattern)));
	float distance_to_panda = distance(point, focus);
	float nearby = 1.0 - smoothstep(radius - 86.0, radius + pattern * 30.0, distance_to_panda);
	float surveyed = texture(explored, UV).r;
	vec2 cloud_edge = vec2(pattern - 0.5, wisps - 0.5) * 31.0;
	float lit = texture(explored, UV + cloud_edge / map_size).g;
	float fog_opacity = mix(1.0, 0.44, surveyed) * (1.0 - max(nearby, lit));
	vec3 purple = mix(vec3(0.15, 0.075, 0.24), vec3(0.42, 0.25, 0.57), pattern);
	purple = mix(purple, vec3(0.57, 0.43, 0.71), wisps * 0.48);
	vec3 shade = mix(vec3(0.065, 0.075, 0.085), vec3(0.12, 0.14, 0.16), pattern);
	vec3 fog_color = mix(purple, shade, surveyed);

	float glow = 0.22 * (1.0 - smoothstep(18.0, 145.0, distance_to_panda));
	float opacity = fog_opacity + glow * (1.0 - fog_opacity);
	vec3 color = (fog_color * fog_opacity
		+ vec3(1.0, 0.85, 0.43) * glow * (1.0 - fog_opacity)) / max(opacity, 0.001);
	COLOR = vec4(color, opacity);
}
