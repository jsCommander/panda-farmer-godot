extends BaseDataRegistry

# --- State ---

var battles: Dictionary[String, BattleData] = {}
var skills: Dictionary[String, SkillData] = {}
var cosmetics: Dictionary[String, CosmeticData] = {}
var campaign: CampaignData

# --- Lifecycle ---

func _ready() -> void:
	for entry: BaseGameData in _find_game_data_in_path("res://game_data/battle/encounters").values():
		if entry is BattleData:
			battles[entry.id] = entry
			for error: String in (entry as BattleData).validate():
				Log.log_error(name, "%s: %s" % [entry.id, error])
	for entry: BaseGameData in _find_game_data_in_path("res://game_data/skill").values():
		if entry is SkillData:
			skills[entry.id] = entry
			for error: String in (entry as SkillData).validate():
				Log.log_error(name, error)
	for entry: BaseGameData in _find_game_data_in_path("res://game_data/cosmetic/items").values():
		if entry is CosmeticData:
			cosmetics[entry.id] = entry
			for error: String in (entry as CosmeticData).validate():
				Log.log_error(name, error)
	campaign = load("res://game_data/campaign/main_campaign.tres")
	for error: String in campaign.validate():
		Log.log_error(name, error)
	for level: CampaignLevelData in campaign.all_levels():
		battles[level.id] = level.create_encounter()

# --- Public ---

func zone_by_id(id: String) -> ZoneData:
	for zone: ZoneData in campaign.zones:
		if zone.id == id:
			return zone
	return null


func level_by_id(id: String) -> CampaignLevelData:
	for level: CampaignLevelData in campaign.all_levels():
		if level.id == id:
			return level
	return null


func zone_for_level(id: String) -> ZoneData:
	for zone: ZoneData in campaign.zones:
		for level: CampaignLevelData in zone.levels:
			if level.id == id:
				return zone
	return null
