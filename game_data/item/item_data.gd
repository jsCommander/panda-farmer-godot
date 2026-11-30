class_name ItemData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export var rarity: Constants.Rarity = Constants.Rarity.COMMON
## A shared item can support several builds without granting extra attacks.
@export var archetypes: Array[Constants.BuildArchetype] = []
## Retained for earned unlocks and purchases, excluded from new campaigns.
@export var legacy_only: bool = false
@export_multiline var description: String
@export var slot: Constants.EquipmentSlotKind
@export var texture: Texture2D
@export var offset: Vector2 = Vector2.ZERO
@export var item_scale: Vector2 = Vector2.ONE
@export var rotation_degrees: float = 0.0
@export var hide_ears: bool = false
@export_range(0, 100) var strength_bonus: int = 0
@export_range(0, 100) var physical_defense_bonus: int = 0
@export_range(0, 100) var magic_defense_bonus: int = 0
@export_range(0, 100) var health_bonus: int = 0
## Intellect bonus; the serialized magic_bonus field remains stable.
@export_range(0, 100) var magic_bonus: int = 0

# --- State ---

var price: int:
	get:
		return ItemPricing.price(health_bonus, strength_bonus, magic_bonus, physical_defense_bonus, magic_defense_bonus)

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id.is_empty() or texture == null:
		errors.append("Item requires id and texture.")
	if display_name.strip_edges().is_empty() or description.strip_edges().is_empty():
		errors.append("Item requires a display name and description: " + id)
	if not Constants.Rarity.values().has(rarity):
		errors.append("Unknown item rarity: " + id)
	for archetype: Constants.BuildArchetype in archetypes:
		if not Constants.BuildArchetype.values().has(archetype) or archetypes.count(archetype) != 1:
			errors.append("Invalid or duplicate item archetype: " + id)
	if not Constants.EquipmentSlotKind.values().has(slot):
		errors.append("Unknown equipment slot kind.")
	if strength_bonus < 0 or physical_defense_bonus < 0 or magic_defense_bonus < 0 or health_bonus < 0 or magic_bonus < 0:
		errors.append("Equipment stats and requirements must be nonnegative.")
	return errors
