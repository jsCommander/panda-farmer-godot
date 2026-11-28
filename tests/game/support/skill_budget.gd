class_name SkillBudget extends RefCounted

# --- Constants ---

const PET_ATTACK_BUDGET: int = 100

# --- State ---

var prices: Array[EffectPrice] = [
	EffectPrice.new("single_physical_damage", 0.5, 50, 0.1, 10),
	EffectPrice.new("single_magical_damage", 0.5, 50, 0.1, 10),
	EffectPrice.new("mass_physical_damage", 0.2, 50, 0.1, 30),
	EffectPrice.new("mass_magical_damage", 0.2, 50, 0.1, 30),
	EffectPrice.new("single_periodic_physical_damage", 0.1, 8, 0.1, 8, true),
	EffectPrice.new("single_periodic_magical_damage", 0.1, 8, 0.1, 8, true),
	EffectPrice.new("mass_periodic_physical_damage", 0.1, 24, 0.1, 24, true),
	EffectPrice.new("mass_periodic_magical_damage", 0.1, 24, 0.1, 24, true),
	EffectPrice.new("single_heal", 0.1, 100, 0.1, 100),
	EffectPrice.new("mass_heal", 0.1, 200, 0.1, 200),
	EffectPrice.new("single_buff", 0.1, 10, 0.1, 10, true),
	EffectPrice.new("mass_buff", 0.1, 20, 0.1, 20, true),
	EffectPrice.new("single_debuff", 0.1, 10, 0.1, 10, true),
	EffectPrice.new("mass_debuff", 0.1, 30, 0.1, 30, true),
	EffectPrice.new("physical_reflect", 0.1, 8, 0.1, 8, true),
	EffectPrice.new("magical_reflect", 0.1, 8, 0.1, 8, true),
	EffectPrice.new("shield", 1.0, 200, 1.0, 200),
	EffectPrice.new("freeze", 1.0, 160, 1.0, 160),
	EffectPrice.new("hint", 1.0, 200, 1.0, 200),
	EffectPrice.new("summon", 1.0, 200, 1.0, 200),
]

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	var ids: Dictionary[String, bool] = {}
	for price: EffectPrice in prices:
		if price == null:
			errors.append("Missing effect price.")
			continue
		errors.append_array(price.validate())
		if ids.has(price.parameter):
			errors.append("Duplicate effect price: " + price.parameter)
		ids[price.parameter] = true
	if ids.size() != 20:
		errors.append("Balance requires all 20 independently priced parameters.")
	return errors


func limit(skill: SkillData) -> int:
	if skill.ordinary_attack:
		return Constants.ORDINARY_ATTACK_BUDGETS[skill.rarity]
	if skill.pet_attack:
		return PET_ATTACK_BUDGET
	if skill.slot != null:
		return Constants.ULTIMATE_BUDGETS[skill.rarity] if skill.slot.kind == Constants.SkillKind.ULTIMATE else Constants.ACTIVE_SKILL_BUDGETS[skill.rarity]
	return 0


func validate_skill(skill: SkillData) -> PackedStringArray:
	if not skill.ordinary_attack and not skill.pet_attack and skill.slot == null:
		return []
	var points: float = cost(skill)
	var budget: int = limit(skill)
	if points < 0.0 or points > budget:
		return ["%s costs %.1f points; budget is %d." % [skill.id, points, budget]]
	return []


func effect_price(parameter: String) -> EffectPrice:
	for price: EffectPrice in prices:
		if price != null and price.parameter == parameter:
			return price
	return null


func breakdown(skill: SkillData) -> Array[Dictionary]:
	var groups: Dictionary[String, Dictionary] = {}
	for effect: SkillEffectData in skill.effects:
		if effect == null:
			return [{"error": "Missing effect", "cost": -1}]
		if effect.duration == -1 or effect.kind == SkillEffectData.Kind.ADD_STAT:
			return [{"error": "Permanent and flat stat bonuses are not budgeted card effects: " + effect.id, "cost": -1}]
		var key: String = _pricing_key(effect)
		var price: EffectPrice = effect_price(_parameter_id(effect))
		if price == null or not effect.validate().is_empty():
			return [{"error": "Unpriced or invalid effect: " + effect.id, "cost": -1}]
		var amount: float = effect.magnitude
		if effect.kind in [SkillEffectData.Kind.FREEZE, SkillEffectData.Kind.HINT]:
			amount = float(effect.duration)
		elif price.repeated:
			amount *= effect.duration
		if not groups.has(key):
			groups[key] = {"parameter": price.parameter, "magnitude": 0.0, "price": price}
		groups[key].magnitude += amount
	var result: Array[Dictionary] = []
	for group: Dictionary in groups.values():
		var price: EffectPrice = group.price
		var parts: Vector2i = price.breakdown(group.magnitude)
		result.append({"parameter": group.parameter, "magnitude": group.magnitude,
			"base": parts.x, "additional": parts.y, "cost": parts.x + parts.y if parts.x >= 0 else -1})
	return result


func cost(skill: SkillData) -> float:
	var total: int = 0
	for entry: Dictionary in breakdown(skill):
		if entry.cost < 0:
			return -1.0
		total += int(entry.cost)
	return float(total)

# --- Private ---

func _parameter_id(effect: SkillEffectData) -> String:
	var scope: String = "mass_" if effect.is_mass() else "single_"
	var damage: String = "physical" if effect.damage_type == SkillEffectData.DamageType.PHYSICAL else "magical"
	match effect.kind:
		SkillEffectData.Kind.DAMAGE:
			return scope + damage + "_damage"
		SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN:
			return scope + "periodic_" + damage + "_damage"
		SkillEffectData.Kind.HEAL:
			return scope + "heal"
		SkillEffectData.Kind.MODIFY_STAT, SkillEffectData.Kind.WEAKEN:
			return scope + ("debuff" if effect.is_debuff() else "buff")
		SkillEffectData.Kind.REFLECT:
			return damage + "_reflect"
		SkillEffectData.Kind.SHIELD:
			return "shield"
		SkillEffectData.Kind.FREEZE:
			return "freeze"
		SkillEffectData.Kind.HINT:
			return "hint"
		SkillEffectData.Kind.SUMMON:
			return "summon"
	return ""


func _pricing_key(effect: SkillEffectData) -> String:
	# Poison and bleeding with identical recipients/type are one periodic purchase.
	var attribute: int = effect.modified_stat if effect.changes_stat() else Constants.CombatStat.NONE
	var sign: int = effect.modifier_sign if effect.changes_stat() else 0
	return "%s:%d:%d:%d" % [_parameter_id(effect), effect.target, attribute, sign]
