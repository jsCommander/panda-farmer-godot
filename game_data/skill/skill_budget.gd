class_name SkillBudget extends Resource

# --- Exports ---

@export var prices: Array[EffectPrice] = []
@export var ordinary_attack_budget: int = 100
@export var pet_attack_budget: int = 100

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
	if ids.size() != 20 or ordinary_attack_budget <= 0 or pet_attack_budget <= 0:
		errors.append("Balance requires all 20 independently priced parameters and positive attack budgets.")
	return errors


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
		var key: String = effect.pricing_key()
		var price: EffectPrice = effect_price(effect.parameter_id())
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
