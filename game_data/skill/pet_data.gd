class_name PetData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export var actor: EnemyData

# --- Public ---

func actions() -> Array[SkillData]:
	return actor.skills


func scaled_for_battle(attack_factor: float, survival_factor: float) -> PetData:
	var result: PetData = duplicate()
	result.actor = _scaled_form(actor, attack_factor, survival_factor)
	return result

# --- Private ---

func _scaled_form(form: EnemyData, attack_factor: float, survival_factor: float) -> EnemyData:
	var scaled: EnemyData = form.duplicate()
	scaled.strength = roundi(form.strength * attack_factor)
	scaled.magic = roundi(form.magic * attack_factor)
	scaled.max_health = roundi(form.max_health * survival_factor)
	scaled.skills = []
	for original: SkillData in form.skills:
		var action: SkillData = original.duplicate()
		action.effects = _scaled_shields(original.effects, survival_factor)
		scaled.skills.append(action)
	return scaled


func _scaled_shields(effects: Array[SkillEffectData], factor: float) -> Array[SkillEffectData]:
	var result: Array[SkillEffectData] = effects.duplicate()
	for index: int in result.size():
		if result[index].kind == SkillEffectData.Kind.SHIELD:
			var shield: SkillEffectData = result[index].duplicate()
			shield.shield_hp = roundi(shield.shield_hp * factor)
			result[index] = shield
	return result
