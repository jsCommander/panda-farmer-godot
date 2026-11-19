class_name CosmeticData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
@export var slot: Constants.CosmeticSlot
@export_range(0, 10000) var price: int = 0
@export var texture: Texture2D
@export var offset: Vector2 = Vector2.ZERO
@export var item_scale: Vector2 = Vector2.ONE
@export var rotation_degrees: float = 0.0
@export var hide_ears: bool = false
@export_range(0, 10) var attack_bonus: int = 0
@export_range(0, 10) var defense_bonus: int = 0
@export_range(0, 100) var health_bonus: int = 0
@export_range(0, 100) var required_stars: int = 0
@export_range(0, 100) var magic_bonus: int = 0
@export_range(0, 100) var summoning_bonus: int = 0


# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id.is_empty() or texture == null or price < 0:
		errors.append("Cosmetic requires id, texture and nonnegative price.")
	if not Constants.CosmeticSlot.values().has(slot):
		errors.append("Unknown cosmetic slot.")
	if attack_bonus < 0 or defense_bonus < 0 or health_bonus < 0 or required_stars < 0 or magic_bonus < 0 or summoning_bonus < 0:
		errors.append("Equipment stats and requirements must be nonnegative.")
	return errors
