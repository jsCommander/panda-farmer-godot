shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform float daylight;
uniform vec2 flicker;
uniform bool lamp;
uniform bool fire;
uniform bool sparks;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1],
		INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV - 0.5;
	float halo = max(0.0, 1.0 - length(p) * (lamp ? 4.1 : 2.0));
	float pulse = sparks ? flicker.x : flicker.y;
	float energy = halo * halo * (fire ? pulse : 1.0) * (lamp ? 0.46 : 0.65);
	if (lamp) {
		float spread = 0.026 + 0.51 * max(p.y,0.0);
		energy += 0.15 * smoothstep(0.02,0.09,p.y) * (1.0 - smoothstep(0.09,0.48,p.y))
			* (1.0 - smoothstep(0.43,1.0,abs(p.x)/spread));
	}
	if (sparks) {
		for (int i = 0; i < 7; i++) {
			float seed = float(i) * 23.41;
			float rise = fract(TIME * (0.43 + 0.11 * sin(seed)) + seed);
			vec2 ember = vec2(0.115 * sin(seed + rise * 3.2), -0.46 * rise);
			float r = length((p - ember) * vec2(1.0,0.67));
			energy += (1.0 - smoothstep(0.002,0.009,r)) * (1.0 - rise) * 1.8;
		}
	}
	ALBEDO = fire ? vec3(1.0,0.40,0.055) : vec3(1.0,0.68,0.21);
	ALPHA = energy * (1.0 - daylight * 0.84);
}
