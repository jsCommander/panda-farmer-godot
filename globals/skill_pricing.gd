class_name SkillPricing extends RefCounted

# --- Public ---

static func purchase_price(effects: Array[SkillEffectData], pet: PetData) -> int:
	var total: int = cost(effects)
	if total < 0 or pet == null:
		return total
	var attack_cost: int = 0
	var forms: Array[EnemyData] = [pet.actor]
	forms.append_array(pet.upgrades)
	for form: EnemyData in forms:
		for attack: SkillData in form.skills:
			var points: int = cost(attack.effects)
			if points < 0:
				return -1
			attack_cost = maxi(attack_cost, points)
	var empowerment_cost: int = cost(pet.final_form_effects)
	if empowerment_cost < 0:
		return -1
	return total + maxi(0, attack_cost - Constants.SUMMON_INCLUDED_ATTACK_COST) \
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
		var amount: float = effect.magnitude
		if effect.kind in [SkillEffectData.Kind.FREEZE, SkillEffectData.Kind.HINT]:
			amount = float(effect.duration)
		elif effect.kind in [SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN,
				SkillEffectData.Kind.MODIFY_STAT, SkillEffectData.Kind.WEAKEN, SkillEffectData.Kind.REFLECT]:
			amount *= effect.duration
		quantities[parameter] = quantities.get(parameter, 0.0) + amount
	var result: Array[Dictionary] = []
	for parameter: String in quantities:
		var amount: float = quantities[parameter]
		var unit_price: int = tariffs[parameter]
		result.append({"parameter": parameter, "magnitude": amount,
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
			return "freeze"
		SkillEffectData.Kind.HINT:
			return "hint"
		SkillEffectData.Kind.SUMMON:
			return "summon"
		SkillEffectData.Kind.CLEANSE:
			return scope + "cleanse"
	return ""
