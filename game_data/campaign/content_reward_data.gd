class_name ContentRewardData extends Resource

# --- Exports ---

@export var content: BaseGameData
@export_range(2, 3) var stars: int = 2

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if content == null or stars not in [2, 3]:
		errors.append("Content reward needs a Resource and a two/three-star result.")
	return errors
