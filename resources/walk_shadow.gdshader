shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
#include "res://resources/walk_light.gdshaderinc"

uniform bool rounded_cap;
varying float strength;
varying vec2 taper;

void vertex() {
	// Ширина квадрата равна опоре, масштаб Y задаёт высоту предмета.
	float width = length(MODEL_MATRIX[0].xyz);
	float height = length(MODEL_MATRIX[1].xyz);
	vec2 local = vec2(UV.x - 0.5, 0.5 - UV.y);
	vec2 offset = (VERTEX.xy - local) * vec2(width,height);
	vec3 anchor = MODEL_MATRIX[3].xyz + INV_VIEW_MATRIX[0].xyz * offset.x + INV_VIEW_MATRIX[1].xyz * offset.y;
	vec2 cast = sun;
	float total = 0.0;
	for (int i = 0; i < count; i++) {
		vec4 lamp = lights[i];
		float weight = influence(anchor.xz, lamp) * (1.0 - daylight);
		vec2 away = anchor.xz - lamp.xy;
		cast += weight * away / max(1.6,length(away));
		total += weight;
	}
	cast /= max(1.0, total + daylight);
	float power = length(cast);
	vec2 axis = power > 0.0001 ? cast / power : vec2(1.0,0.0);
	float reach = min(height * 0.62, width * 1.55) * power;
	// Опора не вращается: к ней добавляется вытяжение вдоль луча.
	vec2 foot = vec2(local.x, -local.y) * 1.23;
	vec2 plane = foot * vec2(width, min(width * 0.62, height * 0.85));
	plane += axis * reach * (0.5 + dot(foot,axis));
	taper = axis * min(power,1.0);
	anchor.xz += plane;
	anchor.y += 0.025;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(anchor,1.0);
	strength = 0.28 + 0.12 * min(power,1.0);
}

void fragment() {
	ALBEDO = vec3(0.09,0.045,0.105);
	vec2 p = (UV - 0.5) * 1.23;
	if (rounded_cap) {
		vec2 side = vec2(-taper.y,taper.x);
		p -= side * dot(side,p) * dot(taper,p) * 0.92;
	}
	ALPHA = strength * (1.0 - smoothstep(0.47,0.50,length(p)));
}
