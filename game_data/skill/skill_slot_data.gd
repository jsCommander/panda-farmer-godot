class_name SkillSlotData extends Resource

# --- Exports ---

@export var id: String
@export var kind: Constants.SkillKind
@export var display_name: String
@export var icon_texture: Texture2D
@export var skill: SkillData:
	set(value):
		skill = value
		if skill != null and skill.slot != null:
			threshold = skill.slot.threshold
@export_range(1, 30) var threshold: int = 1


# --- Public ---

func accepts(candidate: SkillData) -> bool:
	if candidate == null:
		return true
	return candidate.slot != null and candidate.has_pet() == (kind == Constants.SkillKind.PET)
