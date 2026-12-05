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
## Not offered to new profiles. Retired summons are also removed from restored saves.
@export var legacy_only: bool = false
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


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id.is_empty() or display_name.is_empty():
		errors.append("Skill requires an id and name.")
	if description.is_empty() or icon_texture == null or effects.is_empty():
		errors.append("Skill needs a description, icon and effects: " + id)
	if not Constants.Rarity.values().has(rarity):
		errors.append("Unknown skill rarity: " + id)
		return errors
	for archetype: Constants.BuildArchetype in archetypes:
		if not Constants.BuildArchetype.values().has(archetype) or archetypes.count(archetype) != 1:
			errors.append("Invalid or duplicate skill archetype: " + id)
	if not Constants.TargetRule.values().has(target_rule):
		errors.append("Unknown target selection rule: " + id)
	if pet_attack and (slot != null or ordinary_attack):
		errors.append("Pet attacks cannot be equipped by the player: " + id)
	if has_effect(SkillEffectData.Kind.SUMMON):
		if enemy_summon != null:
			if pet != null or slot != null or ordinary_attack or pet_attack:
				errors.append("Enemy summoning cannot use pet data or a player/pet action slot: " + id)
			errors.append_array(enemy_summon.validate())
		else:
			if ordinary_attack or pet_attack or (slot != null and slot.kind != Constants.SkillKind.PET):
				errors.append("Player summoning requires the pet slot: " + id)
			if pet == null:
				errors.append("Summoning skill requires pet or enemy summon data: " + id)
			else:
				errors.append_array(pet.validate())
	elif enemy_summon != null:
		errors.append("Enemy summon data requires a SUMMON effect: " + id)
	var damage: bool = false
	for effect: SkillEffectData in effects:
		if effect == null:
			errors.append("Skill contains a null effect: " + id)
			continue
		damage = damage or effect.deals_damage()
	if slot == null:
		return errors
	errors.append_array(slot.validate())
	if slot.kind in [Constants.SkillKind.SUPPORT, Constants.SkillKind.PET] and damage:
		errors.append("Support cannot deal damage.")
	for effect: SkillEffectData in effects:
		if slot.kind == Constants.SkillKind.PET and effect.kind != SkillEffectData.Kind.SUMMON:
			errors.append("Pet slot only accepts summoning: " + id)
		if slot.kind == Constants.SkillKind.SUPPORT and effect.kind not in [SkillEffectData.Kind.HEAL, SkillEffectData.Kind.CLEANSE, SkillEffectData.Kind.SHIELD, SkillEffectData.Kind.FREEZE, SkillEffectData.Kind.MODIFY_STAT]:
			errors.append("Support requires healing, cleansing, protection or self buffs: " + id)
	if slot.kind == Constants.SkillKind.ATTACK and not damage:
		errors.append("Attack requires damage: " + id)
	if ordinary_attack:
		errors.append("Ordinary attacks cannot occupy a charged slot: " + id)
	return errors
