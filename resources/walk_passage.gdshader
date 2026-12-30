shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float edge = max(p.x, p.y);
	float rim = 1.0 - smoothstep(0.035, 0.12, abs(edge - 0.78));
	ALBEDO = mix(vec3(0.04, 0.86, 0.22), vec3(0.65, 1.0, 0.45), rim);
	ALPHA = (0.50 + 0.38 * rim) * (1.0 - smoothstep(0.8, 1.0, edge));
}
