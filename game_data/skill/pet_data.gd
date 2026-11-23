class_name PetData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export var actor: EnemyData
## Scales health at summoning, and strength/intellect before attacks, from owner intellect.
@export_range(0.0, 5.0) var magic_scaling: float = 1.0

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id.is_empty() or display_name.is_empty() or actor == null:
		errors.append("Pet requires an id, name and actor: " + id)
		return errors
	if not is_finite(magic_scaling) or magic_scaling < 0.0:
		errors.append("Invalid pet scaling: " + id)
	if actor.skills.size() != 1 or not actor.skills[0].pet_attack or actor.skills[0].point_cost() > 100.0:
		errors.append("Pet requires one attack within 100 points: " + id)
	if actor.texture == null:
		errors.append("Pet requires artwork: " + id)
	errors.append_array(actor.validate())
	return errors
