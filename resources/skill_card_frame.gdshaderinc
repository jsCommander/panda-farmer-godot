// The existing card PNG has a saturated green/gold border and an ivory center.
// Use its authored colors as a mask, preserving the irregular outline and alpha.
float card_frame_mask(vec3 art) {
	float saturation = max(art.r, max(art.g, art.b)) - min(art.r, min(art.g, art.b));
	return smoothstep(0.15, 0.3, saturation);
}
