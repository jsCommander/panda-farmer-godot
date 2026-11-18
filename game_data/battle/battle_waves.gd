class_name BattleWaves extends Resource

# --- Exports ---

@export var sizes: PackedInt32Array = PackedInt32Array([1, 2, 3, 3, 4, 4, 5, 5, 6])
@export var choices_after: PackedInt32Array = PackedInt32Array([3, 6])
@export var damage_bonuses: PackedInt32Array = PackedInt32Array([0, 2, 5])
@export_range(0, 5) var challenge_shield: int = 1


# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if sizes.size() != 9 or sizes[0] != 1:
		errors.append("Battles need nine packs, starting with one enemy.")
	for size: int in sizes:
		if size < 1 or size > 6:
			errors.append("Packs must contain 1–6 enemies.")
	if choices_after != PackedInt32Array([3, 6]) or damage_bonuses.size() != 3:
		errors.append("Challenge choices must follow packs three and six, with three power tiers.")
	return errors
