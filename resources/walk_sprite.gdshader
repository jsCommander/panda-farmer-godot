shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://resources/walk_light.gdshaderinc"

uniform sampler2D art : source_color, filter_linear_mipmap, repeat_disable;
uniform bool standing;
uniform bool burning;
uniform bool lantern;
uniform bool house;
uniform bool store;
uniform bool bonfire;
uniform bool hearth;
varying vec2 point;

void vertex() {
	if (standing) {
		vec3 origin = MODEL_MATRIX[3].xyz;
		vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
		vec2 turn = normalize(MODEL_MATRIX[0].xy);
		vec4 right = INV_VIEW_MATRIX[0] * turn.x + INV_VIEW_MATRIX[1] * turn.y;
		vec4 up = INV_VIEW_MATRIX[1] * turn.x - INV_VIEW_MATRIX[0] * turn.y;
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(right * size.x, up * size.y, INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		point = origin.xz + INV_VIEW_MATRIX[0].xz * VERTEX.x * size.x;
	} else {
		point = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
	}
}

void fragment() {
	vec2 uv = UV;
	if (hearth) {
		float mask = 1.0 - smoothstep(0.13,0.265,length((uv - vec2(0.50,0.74)) * vec2(1.0,1.42)));
		uv.y += mask * (flicker.y - 1.0) * 0.26;
		uv.x += mask * 0.014 * sin(TIME * 6.0 + uv.y * 19.0);
	}
	vec4 paint = texture(art, uv) * COLOR;
	float exposure = house ? 0.06 + 0.6 * smoothstep(0.50,1.0,uv.y) : 1.0;
	vec3 lit = illuminate(paint.rgb, point, exposure);
	if (store && distance(uv,vec2(0.65,0.68)) < 0.092 && paint.g > 0.52) {
		lit = mix(vec3(1.0,0.83,0.39),lit,daylight);
	}
	if (burning) {
		float flame = smoothstep(0.62, 0.96, paint.r) * smoothstep(0.12, 0.38, paint.g);
		lit = mix(lit, paint.rgb * vec3(1.12, bonfire ? flicker.x : flicker.y, 0.94), flame);
	}
	ALBEDO = lantern ? paint.rgb * vec3(1.17,1.12,1.0) : lit;
	ALPHA = paint.a;
}
