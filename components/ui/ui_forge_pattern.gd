class_name ForgePattern extends TextureButton

# --- State ---

var recipe: BaseGameData

# --- Lifecycle ---

func _get_drag_data(_position: Vector2) -> Variant:
	var preview: TextureRect = TextureRect.new()
	preview.texture = texture_normal
	preview.self_modulate = self_modulate
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.size = size
	preview.position = -size * 0.5
	var origin: Control = Control.new()
	origin.add_child(preview)
	set_drag_preview(origin)
	return recipe
