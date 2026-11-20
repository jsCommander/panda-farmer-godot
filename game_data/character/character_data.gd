class_name CharacterData extends BaseGameData

# --- Exports ---

@export_range(1, 10000) var max_health: int = 1
@export_range(1, 10000) var strength: int = 1
@export_range(0, 10000) var defense: int = 0
@export_range(0, 10000) var magic: int = 1
@export_range(0, 10000) var summoning: int = 1

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if max_health < 1 or strength < 1 or defense < 0 or magic < 0 or summoning < 0:
		errors.append("Character requires positive health/strength and nonnegative stats.")
	return errors


func value(stat_id: String) -> int:
	match stat_id:
		"max_health":
			return max_health
		"strength":
			return strength
		"defense":
			return defense
		"magic":
			return magic
		"summoning":
			return summoning
	return 0
