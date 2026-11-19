extends BaseDataRegistry

# --- State ---

var battles: Dictionary[String, BattleData] = {}
var skills: Dictionary[String, SkillData] = {}
var skill_effects: Dictionary[String, SkillEffectData] = {}
var cosmetics: Dictionary[String, CosmeticData] = {}
var campaign: CampaignData
var enemies: Dictionary[String, CombatantData] = {}

# --- Lifecycle ---

func _ready() -> void:
	for entry: BaseGameData in _find_game_data_in_path("res://game_data/skill_effect").values():
		if entry is SkillEffectData:
			skill_effects[entry.id] = entry
			for error: String in (entry as SkillEffectData).validate():
				Log.log_error(name, error)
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
	for zone: ZoneData in campaign.zones:
		for level: CampaignLevelData in zone.levels:
			var roster: Array[CombatantData] = level.enemy_roster if not level.enemy_roster.is_empty() else level.encounter.enemies
			for enemy: CombatantData in roster:
				enemies[enemy.id] = enemy
			if level.is_boss:
				enemies[level.id] = level.boss_entry()

# --- Public ---

func ordinary_attacks() -> Array[SkillData]:
	var result: Array[SkillData] = []
	for skill: SkillData in skills.values():
		if skill.ordinary_attack:
			result.append(skill)
	return result


func zone_enemies(zone: ZoneData) -> Array[CombatantData]:
	var result: Array[CombatantData] = []
	var seen: Dictionary[String, bool] = {}
	for level: CampaignLevelData in zone.levels:
		var roster: Array[CombatantData] = level.enemy_roster if not level.enemy_roster.is_empty() else level.encounter.enemies
		for enemy: CombatantData in roster:
			if not seen.has(enemy.id):
				seen[enemy.id] = true
				result.append(enemies[enemy.id])
		if level.is_boss and not seen.has(level.boss_combatant.id):
			seen[level.boss_combatant.id] = true
			result.append(level.boss_entry())
	return result

func loadout_skills() -> Array[SkillData]:
	var result: Array[SkillData] = []
	for skill: SkillData in skills.values():
		if skill.slot != null:
			result.append(skill)
	return result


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
