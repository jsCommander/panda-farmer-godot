shader_type canvas_item;
#include "res://resources/merchant_eyes.gdshaderinc"
void fragment() {
	COLOR = texture(TEXTURE, glance(UV, TIME));
}
