class_name SkillSlotData extends Resource

# --- Exports ---

@export var id: String
@export var kind: Constants.SkillKind
@export var skill_id: String = ""
@export var display_name: String
@export var icon_texture: Texture2D
@export var trigger_text: String
@export_range(1, 30) var threshold: int = 1
@export var power_budget: float = 4.0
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
	return errors
