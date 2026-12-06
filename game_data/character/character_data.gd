class_name CharacterData extends BaseGameData

# --- Exports ---

@export_range(1, 10000) var max_health: int = 1
@export_range(1, 10000) var strength: int = 1
@export_range(0, 10000) var physical_defense: int = 0
@export_range(0, 10000) var magic_defense: int = 0
## Intellect; keep the serialized magic name for content and profile compatibility.
@export_range(0, 10000) var magic: int = 1

# --- Public ---

func value(stat_id: String) -> int:
	match stat_id:
		"max_health":
			return max_health
		"strength":
			return strength
		"physical_defense":
			return physical_defense
		"magic_defense":
			return magic_defense
		"magic":
			return magic
	return 0
