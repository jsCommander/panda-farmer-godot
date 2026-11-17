class_name CatalogTile extends Button

const CONCEALED: ShaderMaterial = preload("res://resources/concealed_art.tres")


func configure(art: Texture2D, title: String, concealed: bool = false, equipped: bool = false) -> void:
	%Artwork.texture = art
	%Artwork.self_modulate = Color.BLACK if concealed else Color.WHITE
	%Artwork.material = CONCEALED if concealed else null
	%Marker.text = "✓" if equipped else ""
	%Marker.visible = equipped
	tooltip_text = "???" if concealed else title
	accessibility_name = tooltip_text
