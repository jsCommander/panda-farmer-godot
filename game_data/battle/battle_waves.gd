class_name BattleWaves extends Resource

# --- Exports ---

@export var sizes: PackedInt32Array = PackedInt32Array([1, 2, 3, 3, 4, 4, 5, 5, 6])
## Retained for old Resource loading only; normal battles never read these values.
@export var choices_after: PackedInt32Array = PackedInt32Array()
@export var damage_bonuses: PackedInt32Array = PackedInt32Array([0, 0, 0])
@export_range(0, 5) var challenge_shield: int = 0


# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if sizes.size() != 9 or sizes[0] != 1:
		errors.append("Battles need nine packs, starting with one enemy.")
	for size: int in sizes:
		if size < 1 or size > 6:
			errors.append("Packs must contain 1–6 enemies.")
	if not choices_after.is_empty() or challenge_shield != 0 or damage_bonuses != PackedInt32Array([0, 0, 0]):
		errors.append("Wave choices and their hidden power bonuses are no longer supported.")
	return errors
