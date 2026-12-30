// Coordinates in the original hustler illustration.
vec2 glance(vec2 uv, float clock) {
	vec2 p = uv * vec2(1011.0, 1007.0);
	float d = min(distance(p, vec2(283.0, 325.0)), distance(p, vec2(446.0, 314.0)));
	float gaze = clamp(5.0 * sin(clock * 2.4 + sin(clock * 3.7)), -1.0, 1.0);
	vec2 shift = vec2(11.0 * gaze, 5.0 * sin(clock * 3.1));
	return uv - shift * (1.0 - smoothstep(21.0, 35.0, d)) / vec2(1011.0, 1007.0);
}
