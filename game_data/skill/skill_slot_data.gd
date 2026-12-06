class_name SkillSlotData extends Resource

# --- Exports ---

@export var id: String
@export var kind: Constants.SkillKind
@export var skill: SkillData
@export var trigger: Constants.SkillTrigger = Constants.SkillTrigger.CORRECT_CHARGE
@export var display_name: String
@export var icon_texture: Texture2D
@export var trigger_text: String
@export_range(1, 30) var threshold: int = 1


# --- Public ---

func accepts(candidate: SkillData) -> bool:
	if candidate == null:
		return true
	if candidate.pet_attack:
		return false
	if trigger == Constants.SkillTrigger.CORRECT_ANSWER:
		return candidate.ordinary_attack and candidate.slot == null
	return not candidate.ordinary_attack and candidate.slot != null and candidate.slot.kind == kind
