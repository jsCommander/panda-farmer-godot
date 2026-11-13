extends BaseDataRegistry

# --- State ---

var battles: Dictionary[String, BattleData] = {}

# --- Lifecycle ---

func _ready() -> void:
	for entry: BaseGameData in _find_game_data_in_path("res://game_data/battle/encounters").values():
		if entry is BattleData:
			battles[entry.id] = entry
			for error: String in (entry as BattleData).validate():
				Log.log_error(name, "%s: %s" % [entry.id, error])
