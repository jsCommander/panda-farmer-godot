class_name SkillData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export var rarity: Constants.Rarity = Constants.Rarity.COMMON
## Recommended builds, not restrictions on equipment or skill assignment.
@export var archetypes: Array[Constants.BuildArchetype] = []
## Short plain-language flavor and action; numeric mechanics belong to effects.
@export_multiline var description: String
@export var icon: String
@export var icon_texture: Texture2D
@export var color: Color = Color.WHITE
## Audio category; particle appearance is configured independently below.
@export var effect_type: Constants.SkillEffectType = Constants.SkillEffectType.IMPACT
## Ranged actions keep the actor at home instead of approaching the recipient.
@export var ranged: bool = false
## Только для выбора навыка в сборке панды. Боевые навыки не обязаны иметь слот.
@export var slot: SkillSlotData
## Общие GameData эффектов. Порядок важен: например, удар, затем ожог.
@export var effects: Array[SkillEffectData] = []
@export var target_rule: Constants.TargetRule = Constants.TargetRule.FIRST_ALIVE
@export var preferred_unafflicted: SkillEffectData.Kind = SkillEffectData.Kind.POISON
@export var ordinary_attack: bool = false
## Shared immutable pet content.
@export var pet: PetData
## Unequippable summon action for any enemy, including bosses.
@export var enemy_summon: EnemySummonData
## Unequippable pet action; may deal damage, heal, buff or weaken instead.
@export var pet_attack: bool = false

@export_group("Cast particles", "cast_")
@export var cast_scene: PackedScene
@export var cast_texture: Texture2D

@export_group("Hit particles", "hit_")
@export var hit_scene: PackedScene
@export var hit_texture: Texture2D

@export_group("After-hit particles", "after_hit_")
@export var after_hit_scene: PackedScene
@export var after_hit_texture: Texture2D

# --- State ---

var price: int:
	get:
		return SkillPricing.purchase_price(effects, pet)

# --- Public ---

func has_effect(kind: SkillEffectData.Kind) -> bool:
	for effect: SkillEffectData in effects:
		if effect != null and effect.kind == kind:
			return true
	return false


func effect_power(kind: SkillEffectData.Kind) -> float:
	var total: float = 0.0
	for effect: SkillEffectData in effects:
		if effect != null and effect.kind == kind:
			total += effect.magnitude
	return total


func effect_duration(kind: SkillEffectData.Kind) -> int:
	var duration: int = 0
	for effect: SkillEffectData in effects:
		if effect != null and effect.kind == kind:
			duration = maxi(duration, effect.duration)
	return duration
