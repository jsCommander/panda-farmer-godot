extends BaseDataRegistry

# --- State ---

var skills: Dictionary[String, SkillData] = {}
var skill_effects: Dictionary[String, SkillEffectData] = {}
var items: Dictionary[String, ItemData] = {}
var campaign: CampaignData
var player_template: PlayerData = preload("res://game_data/player/player.tres")
var enemies: Dictionary[String, EnemyData] = {}
var zones: Dictionary[String, ZoneData] = {}
var levels: Dictionary[String, CampaignLevelData] = {}

# --- Lifecycle ---

func _ready() -> void:
	for entry: BaseGameData in _find_game_data_in_path("res://game_data/skill_effect").values():
		if entry is SkillEffectData:
			skill_effects[entry.id] = entry
			for error: String in (entry as SkillEffectData).validate():
				Log.log_error(name, error)
	for entry: BaseGameData in _find_game_data_in_path("res://game_data/skill").values():
		if entry is SkillData:
			skills[entry.id] = entry
			for error: String in (entry as SkillData).validate():
				Log.log_error(name, error)
	for entry: BaseGameData in _find_game_data_in_path("res://game_data/item").values():
		if entry is ItemData:
			items[entry.id] = entry
			for error: String in (entry as ItemData).validate():
				Log.log_error(name, error)
	for entry: BaseGameData in _find_game_data_in_path("res://game_data/enemy").values():
		if entry is EnemyData:
			enemies[entry.id] = entry
			for error: String in (entry as EnemyData).validate():
				Log.log_error(name, error)
	for entry: BaseGameData in _find_game_data_in_path("res://game_data/campaign/levels").values():
		if entry is CampaignLevelData:
			levels[entry.id] = entry
	for entry: BaseGameData in _find_game_data_in_path("res://game_data/campaign/zones").values():
		if entry is ZoneData:
			zones[entry.id] = entry
	campaign = load("res://game_data/campaign/main_campaign.tres")
	for error: String in player_template.validate():
		Log.log_error(name, error)
	for error: String in campaign.validate():
		Log.log_error(name, error)

# --- Public ---

func ordinary_attacks() -> Array[SkillData]:
	var result: Array[SkillData] = []
	for skill: SkillData in skills.values():
		if skill.ordinary_attack:
			result.append(skill)
	return result


func zone_enemies(zone: ZoneData) -> Array[EnemyData]:
	var result: Array[EnemyData] = []
	for enemy: EnemyData in enemies.values():
		if enemy.zone_id == zone.id:
			result.append(enemy)
	return result

func loadout_skills() -> Array[SkillData]:
	var result: Array[SkillData] = []
	for skill: SkillData in skills.values():
		if skill.slot != null:
			result.append(skill)
	return result


func zone_by_id(id: String) -> ZoneData:
	return zones.get(id)


func level_by_id(id: String) -> CampaignLevelData:
	return levels.get(id)


func zone_for_level(id: String) -> ZoneData:
	for zone: ZoneData in campaign.zones:
		for level: CampaignLevelData in zone.levels:
			if level.id == id:
				return zone
	return null
