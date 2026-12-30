// x,z источника, радиус на земле, сила. Знак радиуса отличает фонарь от огня.
uniform vec4 lights[6];
uniform int count;
uniform int campfire;
uniform vec3 sky;
uniform vec2 sun;
uniform float daylight;
uniform vec2 flicker;

float influence(vec2 point, vec4 lamp) {
	vec2 d = point - lamp.xy;
	// Подвесной фонарь направлен вниз и немного вперёд.
	if (lamp.z < 0.0) {
		d.y = (d.y - 0.85) * 0.84;
	}
	float falloff = max(0.0, 1.0 - dot(d,d) / (lamp.z * lamp.z));
	return lamp.w * falloff * falloff;
}

vec3 illuminate(vec3 ink, vec2 point, float exposure) {
	vec3 glow = vec3(0.0);
	for (int i = 0; i < count; i++) {
		vec4 lamp = lights[i];
		float pulse = i == campfire ? flicker.x : flicker.y;
		vec3 hue = lamp.z < 0.0 ? vec3(1.0,0.75,0.40) : vec3(1.0,0.52,0.15) * pulse;
		glow += hue * influence(point, lamp);
	}
	glow *= exposure * (1.0 - 0.9 * daylight);
	return ink * min(sky + glow, vec3(1.24,1.08,1.03)) + glow * (0.05 + 0.12 * ink.r);
}
