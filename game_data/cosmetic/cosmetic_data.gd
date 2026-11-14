class_name CosmeticData extends BaseGameData

@export var display_name: String
@export_multiline var description: String
@export var slot: Constants.CosmeticSlot
@export_range(0, 10000) var price: int = 0
@export var texture: Texture2D
@export var offset: Vector2 = Vector2.ZERO
@export var item_scale: Vector2 = Vector2.ONE
@export var rotation_degrees: float = 0.0
@export var hide_ears: bool = false


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id.is_empty() or texture == null or price < 0:
		errors.append("Cosmetic requires id, texture and nonnegative price.")
	if not Constants.CosmeticSlot.values().has(slot):
		errors.append("Unknown cosmetic slot.")
	return errors
