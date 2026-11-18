class_name RewardRules extends Resource

# --- Exports ---

@export_range(0.0, 1.0) var combo_bonus: float = 0.15
@export_range(0.0, 1.0) var mistake_penalty: float = 0.2
@export_range(0.0, 1.0) var defeat_factor: float = 0.2
@export_range(0.0, 1.0) var two_star_accuracy: float = 0.8
@export_range(0, 100) var three_star_max_mistakes: int = 0
@export var max_skill_multiplier: float = 1.6


# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if combo_bonus < 0.0 or mistake_penalty < 0.0 or defeat_factor < 0.0 or defeat_factor > 1.0:
		errors.append("Invalid reward multiplier.")
	if two_star_accuracy < 0.0 or two_star_accuracy > 1.0 or three_star_max_mistakes < 0:
		errors.append("Invalid star thresholds.")
	if max_skill_multiplier < 1.0:
		errors.append("Invalid skill reward cap.")
	return errors
