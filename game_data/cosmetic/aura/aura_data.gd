class_name AuraData extends Resource

# --- Exports ---

@export var texture: Texture2D
@export var color: Color = Color.WHITE
@export var lightning_texture: Texture2D

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if texture == null:
		errors.append("Aura requires a texture.")
	return errors
