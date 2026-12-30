class_name SkillData extends BaseGameData

# --- Enums ---

enum Motion { ATTACK, CAST }

# --- Exports ---

@export var display_name: String
@export var rarity: Constants.Rarity = Constants.Rarity.COMMON
## Рекомендуемые сборки, не ограничения на назначение навыка.
@export var archetypes: Array[Constants.BuildArchetype] = []
## Краткое описание характера и действия; числовые правила задаются эффектами.
@export_multiline var description: String
@export var icon: String
@export var icon_texture: Texture2D
@export var color: Color = Color.WHITE
@export var element: Constants.Element = Constants.Element.FIRE
## Стихийное действие при попадании. Обычный взмах и усиления сохраняют собственные эффекты.
@export var elemental_hit: bool = false
## При дальнем действии боец не подходит к получателю.
@export var ranged: bool = false
## Жест монстра. Для панды жест определяется эффектами навыка.
@export var motion: Motion = Motion.ATTACK
## Только для выбора навыка в сборке панды. Боевые навыки не обязаны иметь слот.
@export var slot: SkillSlotData
## Общие GameData эффектов. Порядок важен: например, удар, затем ожог.
@export var effects: Array[SkillEffectData] = []
@export var target_rule: Constants.TargetRule = Constants.TargetRule.FIRST_ALIVE
@export var preferred_unafflicted: SkillEffectData.Kind = SkillEffectData.Kind.POISON
@export var ordinary_attack: bool = false
@export var can_upgrade: bool = false
## Общий неизменяемый ресурс питомца.
@export var pet: PetData
## Неназначаемый навык призыва для врагов, включая боссов.
@export var enemy_summon: EnemySummonData
## Сколько следующих ответов враг пропускает перед повтором этого навыка.
@export_range(0, 30) var cooldown: int = 0

@export_group("Частицы применения", "cast_")
@export var cast_scene: PackedScene
@export var cast_texture: Texture2D

@export_group("Частицы попадания", "hit_")
@export var hit_scene: PackedScene
@export var hit_texture: Texture2D

@export_group("Частицы после попадания", "after_hit_")
@export var after_hit_scene: PackedScene
@export var after_hit_texture: Texture2D

# --- State ---

var resonance: bool = false

var price: int:
	get:
		return SkillPricing.purchase_price(effects, pet)

# --- Public ---

func panda_motion() -> Motion:
	if has_effect(SkillEffectData.Kind.SUMMON):
		return Motion.CAST
	for effect: SkillEffectData in effects:
		if effect.kind == SkillEffectData.Kind.DAMAGE:
			return Motion.ATTACK if effect.damage_type == SkillEffectData.DamageType.PHYSICAL else Motion.CAST
	return Motion.CAST


func chooses_enemy() -> bool:
	if target_rule != Constants.TargetRule.FIRST_ALIVE:
		return false
	var single: bool = false
	for effect: SkillEffectData in effects:
		if effect.target == SkillEffectData.Target.ALL_OPPONENTS:
			return false
		if effect.target == SkillEffectData.Target.OPPONENT:
			single = true
	return single


func has_pet() -> bool:
	return pet != null


func is_equippable() -> bool:
	return slot != null


func experience_per_level() -> int:
	return Constants.ORDINARY_ATTACK_LEVEL_XP if ordinary_attack else Constants.SKILL_LEVEL_XP


func at_level(level: int) -> SkillData:
	if not can_upgrade or level <= 1:
		return self
	var scaled: SkillData = duplicate()
	scaled.effects = effects.duplicate()
	var multiplier: float = minf(pow(1.08, level - 1), Constants.MAX_COMBAT_SCALING)
	for index: int in effects.size():
		if effects[index].kind == SkillEffectData.Kind.DAMAGE:
			var effect: SkillEffectData = effects[index].duplicate()
			effect.damage_multiplier *= multiplier
			scaled.effects[index] = effect
	return scaled


func forged(rank: int, affinity: int) -> SkillData:
	var result: SkillData = duplicate()
	result.rarity = rank as Constants.Rarity
	result.resonance = rank >= Constants.Rarity.EPIC and affinity >= 8
	var factor: float = 1.0 + 0.1 * rank + (0.15 if affinity >= 4 else 0.0)
	result.effects = []
	for source: SkillEffectData in effects:
		var effect: SkillEffectData = source.duplicate()
		effect.damage_multiplier *= factor
		effect.heal_fraction = minf(1.0, effect.heal_fraction * factor)
		effect.shield_hp = roundi(effect.shield_hp * factor)
		effect.stat_change_fraction = minf(1.0, effect.stat_change_fraction * factor)
		effect.stat_change_points = roundi(effect.stat_change_points * factor)
		if result.resonance and element == Constants.Element.FIRE and effect.kind == SkillEffectData.Kind.BURN:
			effect.damage_multiplier *= 2.0
		result.effects.append(effect)
	return result


func has_effect(kind: SkillEffectData.Kind) -> bool:
	for effect: SkillEffectData in effects:
		if effect != null and effect.kind == kind:
			return true
	return false


func effect_duration(kind: SkillEffectData.Kind) -> int:
	var duration: int = 0
	for effect: SkillEffectData in effects:
		if effect != null and effect.kind == kind:
			duration = maxi(duration, effect.duration)
	return duration
