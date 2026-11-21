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
## Формы призываемого питомца; вложенный ресурс навыка своей зоны.
@export var pet: PetData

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


func effect_power(kind: SkillEffectData.Kind) -> int:
	var total: int = 0
	for effect: SkillEffectData in effects:
		if effect != null and effect.kind == kind:
			total += effect.power
	return total


func effect_duration(kind: SkillEffectData.Kind) -> int:
	var duration: int = 0
	for effect: SkillEffectData in effects:
		if effect != null and effect.kind == kind:
			duration = maxi(duration, effect.duration)
	return duration


func point_cost() -> float:
	return slot.balance.cost(self) if slot != null and slot.balance != null else 0.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id.is_empty() or display_name.is_empty():
		errors.append("Skill requires an id and name.")
	if description.is_empty() or icon_texture == null or effects.is_empty():
		errors.append("Skill needs a description, icon and effects: " + id)
	if price < 0:
		errors.append("Skill prices cannot be negative.")
	if has_effect(SkillEffectData.Kind.SUMMON):
		if pet == null:
			errors.append("Summoning skill requires pet data: " + id)
		else:
			errors.append_array(pet.validate())
	var damage: bool = false
	for effect: SkillEffectData in effects:
		if effect == null:
			errors.append("Skill contains a null effect: " + id)
			continue
		errors.append_array(effect.validate())
		damage = damage or effect.deals_damage()
	# A slot is a player loadout rule, not a requirement of a combat skill.
	if slot == null:
		return errors
	errors.append_array(slot.validate())
	if not is_equal_approx(point_cost(), slot.power_budget):
		errors.append("%s costs %.1f points; slot budget is %.1f." % [id, point_cost(), slot.power_budget])
	if slot.kind == Constants.SkillKind.SUPPORT and damage:
		errors.append("Support cannot deal damage.")
	if slot.kind == Constants.SkillKind.ATTACK and not damage and not has_effect(SkillEffectData.Kind.SUMMON):
		errors.append("Attack requires damage or a summon.")
	if ordinary_attack:
		errors.append("Ordinary attacks cannot occupy a charged slot: " + id)
	if not Constants.TargetRule.values().has(target_rule):
		errors.append("Unknown target selection rule: " + id)
	return errors
