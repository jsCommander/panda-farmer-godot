class_name PetData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export var actor: EnemyData
## Second and third forms, reached by reusing the charged summon.
@export var upgrades: Array[EnemyData] = []
## Scales health at summoning, and strength/intellect before actions, from owner intellect.
@export_range(0.0, 5.0) var magic_scaling: float = 1.0
## Reusing the summon at the final form applies these pet buffs or shields instead.
@export var final_form_effects: Array[SkillEffectData] = [
	preload("res://game_data/skill_effect/common/summoning_empowered_strength.tres"),
	preload("res://game_data/skill_effect/common/summoning_empowered_magic.tres"),
]

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id.is_empty() or display_name.is_empty() or actor == null:
		errors.append("Pet requires an id, name and actor: " + id)
		return errors
	if not is_finite(magic_scaling) or magic_scaling < 0.0:
		errors.append("Invalid pet scaling: " + id)
	if upgrades.size() != 2:
		errors.append("Pet requires exactly three forms (actor and two upgrades): " + id)
	if final_form_effects.is_empty():
		errors.append("Pet requires final-form summon effects: " + id)
	for effect: SkillEffectData in final_form_effects:
		if effect == null or effect.target != SkillEffectData.Target.PET:
			errors.append("Final-form summon effects must target the pet: " + id)
			continue
		if effect.kind != SkillEffectData.Kind.SHIELD and (effect.kind != SkillEffectData.Kind.MODIFY_STAT \
				or effect.modifier_sign != 1 or effect.duration <= 0):
			errors.append("Final-form summon effects must be temporary pet stat buffs or shields: " + id)
	var forms: Array[EnemyData] = [actor]
	forms.append_array(upgrades)
	for form: EnemyData in forms:
		if form == null:
			errors.append("Pet contains a null form: " + id)
			continue
		if form.skills.size() != 1 or form.skills[0] == null or not form.skills[0].pet_attack:
			errors.append("Pet form requires one pet action marked pet_attack: " + id + "/" + form.id)
		if form.texture == null:
			errors.append("Pet form requires artwork: " + id + "/" + form.id)
		errors.append_array(form.validate())
	return errors
