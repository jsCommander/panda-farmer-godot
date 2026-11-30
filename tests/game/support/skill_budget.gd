class_name SkillBudget extends RefCounted

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	for parameter: String in Constants.SKILL_EFFECT_PRICES:
		var unit_price: int = Constants.SKILL_EFFECT_PRICES[parameter]
		if parameter.is_empty() or unit_price <= 0:
			errors.append("Effect prices need a parameter and a positive unit price: " + parameter)
	if Constants.SKILL_EFFECT_PRICES.size() != 22:
		errors.append("Balance requires all 22 independently priced parameters.")
	return errors


func limit(skill: SkillData) -> int:
	if skill.ordinary_attack:
		return Constants.ORDINARY_ATTACK_BUDGETS[skill.rarity]
	if skill.pet_attack:
		return Constants.PET_ATTACK_BUDGETS[skill.rarity]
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


func breakdown(skill: SkillData) -> Array[Dictionary]:
	return SkillPricing.breakdown(skill.effects)


func cost(skill: SkillData) -> float:
	return float(skill.price)
