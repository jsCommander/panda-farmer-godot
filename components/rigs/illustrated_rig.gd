class_name IllustratedRig extends Node2D

# --- @onready ---

@onready var artwork: Sprite2D = %Artwork

# --- Public ---

func configure(texture: Texture2D, frame: Vector2, artwork_scale: float) -> void:
	artwork.texture = texture
	artwork.scale = Vector2.ONE * artwork_scale
	artwork.position = Vector2(-frame.x * 0.5, -frame.y)


func ground_contact(snap_to_ground: bool = false) -> Rect2:
	var image: Image = artwork.texture.get_image()
	var bounds: Rect2i = image.get_used_rect()
	assert(bounds.has_area(), "Fighter artwork must have a visible silhouette.")
	var band_height: int = maxi(1, roundi(bounds.size.y * 0.08))
	var band: Rect2i = Rect2i(0, bounds.end.y - band_height, image.get_width(), band_height)
	var footprint: Rect2i = image.get_region(band).get_used_rect()
	if snap_to_ground:
		artwork.position.y = -bounds.end.y * artwork.scale.y
	return Rect2(artwork.position + Vector2(band.position + footprint.position) * artwork.scale,
		Vector2(footprint.size) * artwork.scale)
