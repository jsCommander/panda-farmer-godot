class_name PlayerData extends CombatantData

# --- Exports ---

@export var skill_slots: Array[SkillSlotData] = []
@export var default_skills: Array[SkillData] = []
@export_range(0, 10000) var starting_coins: int = 0


# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = super.validate()
	if starting_coins < 0:
		errors.append("Starting coins cannot be negative.")
	if skill_slots.size() != 3 or default_skills.size() != 3:
		errors.append("Player needs three skill slots and default skills.")
	for index: int in skill_slots.size():
		if skill_slots[index] == null or skill_slots[index].kind != index:
			errors.append("Slots must be attack, support, ultimate.")
		else:
			errors.append_array(skill_slots[index].validate())
	for index: int in default_skills.size():
		var skill: SkillData = default_skills[index]
		if skill == null or skill.slot == null or skill.slot.kind != index or skill.price != 0:
			errors.append("Default skill is missing or does not fit its slot.")
		else:
			errors.append_array(skill.validate())
	return errors
