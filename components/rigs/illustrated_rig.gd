class_name IllustratedRig extends Node2D

# --- @onready ---

@onready var artwork: Sprite2D = %Artwork

# --- Public ---

func configure(texture: Texture2D) -> void:
	artwork.texture = texture
