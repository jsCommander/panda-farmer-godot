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
@export var power_budget: float = 200.0
@export var balance: SkillBudget


# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if threshold <= 0 or power_budget <= 0.0 or balance == null:
		errors.append("Slot requires positive threshold, budget and balance rules.")
	if balance != null:
		errors.append_array(balance.validate())
	if not Constants.SkillKind.values().has(kind):
		errors.append("Unknown slot kind.")
	if not Constants.SkillTrigger.values().has(trigger):
		errors.append("Unknown skill activation rule.")
	return errors


func accepts(candidate: SkillData) -> bool:
	if candidate == null:
		return true
	if balance == null or balance.cost(candidate) < 0.0 or balance.cost(candidate) > power_budget or candidate.pet_attack:
		return false
	if trigger == Constants.SkillTrigger.CORRECT_ANSWER:
		return candidate.ordinary_attack and candidate.slot == null
	return not candidate.ordinary_attack and candidate.slot != null and candidate.slot.kind == kind
