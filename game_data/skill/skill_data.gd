class_name SkillData extends BaseGameData

# --- Exports ---

@export var display_name: String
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
@export_range(0, 10000) var price: int = 0
## Общие GameData эффектов. Порядок важен: например, удар, затем ожог.
@export var effects: Array[SkillEffectData] = []
@export var target_rule: Constants.TargetRule = Constants.TargetRule.FIRST_ALIVE
@export var preferred_unafflicted: SkillEffectData.Kind = SkillEffectData.Kind.POISON
@export var ordinary_attack: bool = false
## Shared immutable pet content.
@export var pet: PetData
@export var pet_attack: bool = false
@export var balance: SkillBudget = preload("res://game_data/skill/balance.tres")

@export_group("Cast particles", "cast_")
@export var cast_scene: PackedScene
@export var cast_texture: Texture2D

@export_group("Hit particles", "hit_")
@export var hit_scene: PackedScene
@export var hit_texture: Texture2D

@export_group("After-hit particles", "after_hit_")
@export var after_hit_scene: PackedScene
@export var after_hit_texture: Texture2D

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


func point_cost() -> float:
	return balance.cost(self) if balance != null else -1.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id.is_empty() or display_name.is_empty():
		errors.append("Skill requires an id and name.")
	if description.is_empty() or icon_texture == null or effects.is_empty():
		errors.append("Skill needs a description, icon and effects: " + id)
	if price < 0:
		errors.append("Skill prices cannot be negative.")
	if balance == null:
		errors.append("Skill requires balance rules: " + id)
		return errors
	if not Constants.TargetRule.values().has(target_rule):
		errors.append("Unknown target selection rule: " + id)
	if pet_attack and (slot != null or ordinary_attack):
		errors.append("Pet attacks cannot be equipped by the player: " + id)
	if has_effect(SkillEffectData.Kind.SUMMON):
		if ordinary_attack or pet_attack or (slot != null and slot.kind != Constants.SkillKind.TACTIC):
			errors.append("Player summoning requires the tactic/support slot: " + id)
		if pet == null:
			errors.append("Summoning skill requires pet data: " + id)
		else:
			errors.append_array(pet.validate())
	var damage: bool = false
	for effect: SkillEffectData in effects:
		if effect == null:
			errors.append("Skill contains a null effect: " + id)
			continue
		damage = damage or effect.deals_damage()
	var limit: float = slot.power_budget if slot != null else float(balance.pet_attack_budget if pet_attack else balance.ordinary_attack_budget)
	if (slot != null or ordinary_attack or pet_attack) and (point_cost() < 0.0 or point_cost() > limit):
		errors.append("%s costs %.1f points; budget is %.1f." % [id, point_cost(), limit])
	# Enemy actions have no player slot budget.
	if slot == null:
		return errors
	errors.append_array(slot.validate())
	if slot.kind in [Constants.SkillKind.SUPPORT, Constants.SkillKind.TACTIC] and damage:
		errors.append("Support cannot deal damage.")
	for effect: SkillEffectData in effects:
		if slot.kind == Constants.SkillKind.TACTIC and effect.target == SkillEffectData.Target.PET:
			errors.append("Pet-only enhancements must not compete with summoning in the tactic slot: " + id)
		if slot.kind == Constants.SkillKind.TACTIC and effect.kind not in [SkillEffectData.Kind.MODIFY_STAT, SkillEffectData.Kind.WEAKEN, SkillEffectData.Kind.SUMMON]:
			errors.append("Tactic only accepts buffs, debuffs and summons: " + id)
		if slot.kind == Constants.SkillKind.SUPPORT and effect.kind not in [SkillEffectData.Kind.HEAL, SkillEffectData.Kind.SHIELD, SkillEffectData.Kind.FREEZE, SkillEffectData.Kind.HINT]:
			errors.append("Defensive support only accepts healing, shields, hints and cancelled actions: " + id)
	if slot.kind == Constants.SkillKind.ATTACK and not damage:
		errors.append("Attack requires damage: " + id)
	if ordinary_attack:
		errors.append("Ordinary attacks cannot occupy a charged slot: " + id)
	return errors
