class_name EffectPrice extends RefCounted

# --- State ---

var parameter: String
var base_magnitude: float
var base_price: int
var step_magnitude: float
var step_price: int
var repeated: bool

# --- Lifecycle ---

func _init(id: String, base_amount: float, base_points: int, step_amount: float,
		step_points: int, per_tick: bool = false) -> void:
	parameter = id
	base_magnitude = base_amount
	base_price = base_points
	step_magnitude = step_amount
	step_price = step_points
	repeated = per_tick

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
