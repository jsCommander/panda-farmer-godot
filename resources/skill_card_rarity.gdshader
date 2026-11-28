shader_type canvas_item;

#include "res://resources/skill_card_frame.gdshaderinc"

uniform vec4 frame_color : source_color = vec4(0.57, 0.6, 0.63, 1.0);
varying vec4 item_color;

void vertex() {
	item_color = COLOR;
}

void fragment() {
	vec4 art = texture(TEXTURE, UV);
	float value = max(art.r, max(art.g, art.b));
	vec3 tint = frame_color.rgb * min(1.0, value * 1.2);
	COLOR = vec4(mix(art.rgb, tint, card_frame_mask(art.rgb)), art.a) * item_color;
}
