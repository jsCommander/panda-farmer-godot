shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://resources/merchant_eyes.gdshaderinc"
uniform sampler2D portrait : source_color, filter_linear_mipmap;
void fragment() {
	vec4 ink = texture(portrait, glance(UV, TIME));
	ALBEDO = ink.rgb;
	ALPHA = ink.a;
}
