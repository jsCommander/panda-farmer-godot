class_name SkillPricing extends RefCounted

# --- Public ---

static func purchase_price(effects: Array[SkillEffectData], pet: PetData) -> int:
	var total: int = cost(effects)
	if total < 0 or pet == null:
		return total
	var action_cost: int = 0
	for action: SkillData in pet.actions():
		var points: int = cost(action.effects)
		if points < 0:
			return -1
		action_cost = maxi(action_cost, points)
	var empowerment_cost: int = cost(pet.final_form_effects)
	if empowerment_cost < 0:
		return -1
	return total + maxi(0, action_cost - Constants.SUMMON_INCLUDED_ACTION_COST) \
		+ maxi(0, empowerment_cost - Constants.SUMMON_INCLUDED_EMPOWERMENT_COST)


static func cost(effects: Array[SkillEffectData], tariffs: Dictionary[String, int] = Constants.SKILL_EFFECT_PRICES) -> int:
	var total: int = 0
	for entry: Dictionary in breakdown(effects, tariffs):
		if entry.cost < 0:
			return -1
		total += int(entry.cost)
	return total


static func breakdown(effects: Array[SkillEffectData], tariffs: Dictionary[String, int] = Constants.SKILL_EFFECT_PRICES) -> Array[Dictionary]:
	var quantities: Dictionary[String, float] = {}
	for effect: SkillEffectData in effects:
		if effect == null:
			return [{"error": "Missing effect", "cost": -1}]
		if effect.duration == -1 or effect.kind == SkillEffectData.Kind.ADD_STAT:
			return [{"error": "Permanent and flat stat bonuses are not priced card effects: " + effect.id, "cost": -1}]
		var parameter: String = _parameter_id(effect)
		if not tariffs.has(parameter):
			return [{"error": "Unpriced effect: " + effect.id, "cost": -1}]
		var amount: float = 0.0
		match effect.kind:
			SkillEffectData.Kind.DAMAGE:
				amount = effect.damage_multiplier
			SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN, SkillEffectData.Kind.REFLECT:
				amount = effect.damage_multiplier * effect.duration
			SkillEffectData.Kind.HEAL:
				amount = effect.heal_fraction
			SkillEffectData.Kind.SHIELD:
				amount = effect.shield_hp
			SkillEffectData.Kind.MODIFY_STAT, SkillEffectData.Kind.WEAKEN:
				amount = effect.stat_change_fraction * effect.duration
			SkillEffectData.Kind.FREEZE:
				amount = effect.duration
			SkillEffectData.Kind.SUMMON, SkillEffectData.Kind.CLEANSE:
				amount = 1.0
		quantities[parameter] = quantities.get(parameter, 0.0) + amount
	var result: Array[Dictionary] = []
	for parameter: String in quantities:
		var amount: float = quantities[parameter]
		var unit_price: int = tariffs[parameter]
		result.append({"parameter": parameter, "quantity": amount,
			"unit_price": unit_price, "cost": roundi(amount * unit_price)})
	return result

# --- Private ---

static func _parameter_id(effect: SkillEffectData) -> String:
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
			return scope + "freeze"
		SkillEffectData.Kind.SUMMON:
			return "summon"
		SkillEffectData.Kind.CLEANSE:
			return scope + "cleanse"
	return ""
