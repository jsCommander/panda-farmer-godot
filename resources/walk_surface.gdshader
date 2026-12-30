shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://resources/walk_light.gdshaderinc"

uniform sampler2D art : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec2 tiling = vec2(1.0);
varying vec2 point;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec4 paint = texture(art, UV * tiling);
	if (paint.a < 0.5) { discard; }
	ALBEDO = illuminate(paint.rgb * tint, point, 1.0);
}
