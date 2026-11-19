class_name PetData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export var forms: Array[CombatantData] = []
@export_range(0.0, 5.0) var summoning_scaling: float = 1.0

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id.is_empty() or display_name.is_empty() or forms.size() != 3:
		errors.append("Pet requires an id, name and exactly three forms: " + id)
	if not is_finite(summoning_scaling) or summoning_scaling < 0.0:
		errors.append("Invalid pet scaling: " + id)
	for form: CombatantData in forms:
		if form == null:
			errors.append("Pet contains a null form: " + id)
		else:
			errors.append_array(form.validate())
			if form.texture == null:
				errors.append("Pet form requires artwork: " + form.id)
	return errors
