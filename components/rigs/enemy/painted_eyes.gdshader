shader_type canvas_item;

uniform sampler2D pupils : source_color, repeat_disable;
uniform vec2 pupil_origin;
uniform vec2 gaze;
uniform vec4 regions[4];
uniform int eye_count;
uniform vec4 skin : source_color;
uniform vec4 sclera : source_color;
uniform float closure;
uniform bool has_pupils;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

vec4 pupil_at(vec2 point) {
	vec2 uv = (point - pupil_origin) / vec2(textureSize(pupils, 0));
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		return vec4(0.0);
	}
	return texture(pupils, uv);
}

void fragment() {
	vec2 point = UV / TEXTURE_PIXEL_SIZE;
	vec4 paint = texture(TEXTURE, UV);
	if (has_pupils) {
		// Restore the white under the original pupil, then clip the glance to the eye.
		vec4 old = pupil_at(point);
		vec4 moved = pupil_at(point - gaze);
		paint.rgb = mix(paint.rgb, sclera.rgb, old.a);
		paint.rgb = mix(paint.rgb, moved.rgb, moved.a);
		paint.a = min(1.0, paint.a + old.a);
	}
	if (closure > 0.0) {
		vec2 local = vec2(0.0);
		float closest = 10000.0;
		for (int i = 0; i < eye_count; i++) {
			vec2 delta = (point - regions[i].xy) / regions[i].zw;
			if (dot(delta, delta) < closest) {
				closest = dot(delta, delta);
				local = delta;
			}
		}
		float line = abs(local.y - 0.15 + 0.18 * local.x * local.x);
		float edge = 1.4 * (1.0 - closure);
		vec3 lid = mix(vec3(0.025), skin.rgb, smoothstep(0.05, 0.14, abs(line - edge)));
		paint.rgb = mix(paint.rgb, lid, smoothstep(edge - 0.08, edge, line));
	}
	COLOR = paint * tint;
}
