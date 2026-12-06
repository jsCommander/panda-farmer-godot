class_name ItemData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export var rarity: Constants.Rarity = Constants.Rarity.COMMON
## A shared item can support several builds without granting extra attacks.
@export var archetypes: Array[Constants.BuildArchetype] = []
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
