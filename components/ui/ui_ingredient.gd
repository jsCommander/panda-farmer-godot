class_name Ingredient extends TextureRect

# --- Signals ---

signal placed

# --- Exports ---

@export var source: bool

# --- State ---

var available: bool

# --- Lifecycle ---

func _get_drag_data(_position: Vector2) -> Variant:
	if not source or not available:
		return null
	var preview: Control = Control.new()
	var icon: TextureRect = TextureRect.new()
	icon.texture = texture
	icon.material = material
	icon.self_modulate = self_modulate
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size = size
	icon.position = -size * 0.5
	preview.add_child(icon)
	set_drag_preview(preview)
	return texture


func _can_drop_data(_position: Vector2, data: Variant) -> bool:
	return not source and available and data == texture


func _drop_data(_position: Vector2, _data: Variant) -> void:
	placed.emit()
