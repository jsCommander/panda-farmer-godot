class_name RewardRules extends Resource

# --- Exports ---

@export_range(0.0, 1.0) var combo_bonus: float = 0.15
@export_range(0.0, 1.0) var mistake_penalty: float = 0.2
@export_range(0.0, 1.0) var defeat_factor: float = 0.2
@export_range(0.0, 1.0) var two_star_accuracy: float = 0.7
@export_range(0.0, 1.0) var three_star_accuracy: float = 0.9
## Legacy content field, no longer used to award stars.
@export_range(0, 100) var three_star_max_mistakes: int = 0
@export var max_skill_multiplier: float = 1.6


# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if combo_bonus < 0.0 or mistake_penalty < 0.0 or defeat_factor < 0.0 or defeat_factor > 1.0:
		errors.append("Invalid reward multiplier.")
	if not is_finite(two_star_accuracy) or not is_finite(three_star_accuracy) \
			or two_star_accuracy < 0.0 or three_star_accuracy > 1.0 \
			or three_star_accuracy < two_star_accuracy or three_star_max_mistakes < 0:
		errors.append("Invalid star thresholds.")
	if max_skill_multiplier < 1.0:
		errors.append("Invalid skill reward cap.")
	return errors
