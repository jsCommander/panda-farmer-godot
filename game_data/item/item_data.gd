class_name ItemData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export var rarity: Constants.Rarity = Constants.Rarity.COMMON
## A shared item can support several builds without granting extra attacks.
@export var archetypes: Array[Constants.BuildArchetype] = []
@export_multiline var description: String
@export var slot: Constants.EquipmentSlotKind
@export_file("*.png") var texture_path: String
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
@export var growth_stat: Constants.CombatStat = Constants.CombatStat.NONE

@export_group("Эффекты экипировки")
@export_file("*.png") var particle_texture_path: String
## Область разлёта на картинке предмета, в координатах от 0 до 1.
@export var particle_spread: Rect2 = Rect2(0.4, 0.4, 0.2, 0.2)

# --- State ---

var texture: Texture2D:
	get:
		return load(texture_path) as Texture2D if not texture_path.is_empty() else null
var particle_texture: Texture2D:
	get:
		return load(particle_texture_path) as Texture2D if not particle_texture_path.is_empty() else null

var price: int:
	get:
		return ItemPricing.price(health_bonus, strength_bonus, magic_bonus, physical_defense_bonus, magic_defense_bonus)

var earns_experience: bool:
	get:
		return growth_stat != Constants.CombatStat.NONE

# --- Public ---

func growth_bonus(stat: Constants.CombatStat, item_level: int) -> int:
	if growth_stat != stat:
		return 0
	match stat:
		Constants.CombatStat.STRENGTH:
			return _growth(strength_bonus, item_level, 1.045)
		Constants.CombatStat.MAGIC:
			return _growth(magic_bonus, item_level, 1.045)
		_:
			return maxi(0, item_level - 1)


func health_at_level(item_level: int) -> int:
	if slot == Constants.EquipmentSlotKind.HEAD and growth_stat != Constants.CombatStat.NONE:
		return health_bonus + _growth(health_bonus, item_level, 1.025)
	return health_bonus

# --- Private ---

func _growth(base: int, level: int, rate: float) -> int:
	var upgrades: int = maxi(0, level - 1)
	var multiplier: float = minf(pow(rate, upgrades), Constants.MAX_COMBAT_SCALING)
	return maxi(upgrades, roundi(base * (multiplier - 1.0)))


class Prepared extends RefCounted:
	# --- State ---

	var data: ItemData
	var texture: Texture2D
	var particle_texture: Texture2D

	# --- Lifecycle ---

	func _init(source: ItemData) -> void:
		data = source
