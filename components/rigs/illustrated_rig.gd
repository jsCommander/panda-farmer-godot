class_name IllustratedRig extends Node2D

# --- @onready ---

@onready var artwork: Sprite2D = %Artwork

# --- Public ---

func configure(texture: Texture2D, frame: Vector2, artwork_scale: float) -> void:
	artwork.texture = texture
	artwork.scale = Vector2.ONE * artwork_scale
	artwork.position = Vector2(-frame.x * 0.5, -frame.y)
