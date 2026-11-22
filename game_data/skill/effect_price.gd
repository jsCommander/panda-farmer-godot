class_name EffectPrice extends Resource

# --- Exports ---

@export var parameter: String
@export var base_magnitude: float = 0.1
@export var base_price: int = 1
@export var step_magnitude: float = 0.1
@export var step_price: int = 1
@export var repeated: bool = false

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if parameter.is_empty() or not is_finite(base_magnitude) or base_magnitude <= 0.0 \
			or not is_finite(step_magnitude) or step_magnitude <= 0.0 or base_price <= 0 or step_price <= 0:
		errors.append("Effect prices need a parameter, positive base and positive additional steps.")
	return errors


func breakdown(magnitude: float) -> Vector2i:
	if not is_finite(magnitude) or magnitude + 0.00001 < base_magnitude:
		return Vector2i(-1, -1)
	var steps: float = (magnitude - base_magnitude) / step_magnitude
	if not is_equal_approx(steps, roundf(steps)):
		return Vector2i(-1, -1)
	return Vector2i(base_price, roundi(steps) * step_price)
