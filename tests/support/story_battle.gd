class_name StoryBattle extends RefCounted

# --- Public ---

static func enemy(health: int = 50, strength: int = 1) -> EnemyData:
	var result: EnemyData = preload("res://game_data/enemy/forest_goblin.tres").duplicate() as EnemyData
	result.max_health = health
	result.strength = strength
	return result


static func wave(enemies: Array[EnemyData]) -> BattleWaveData:
	var result: BattleWaveData = BattleWaveData.new()
	result.enemies = enemies
	return result


static func level(waves: Array[BattleWaveData]) -> CampaignLevelData:
	var result: CampaignLevelData = preload("res://game_data/campaign/levels/forest_nouns.tres").duplicate() as CampaignLevelData
	result.waves = waves
	return result


static func training() -> CampaignLevelData:
	return level([wave([enemy()])])


static func actor(health: int, strength: int, defense: int = 0) -> BattleCombatantState:
	var stats: CharacterData = CharacterData.new()
	stats.max_health = health
	stats.strength = strength
	stats.defense = defense
	var result: BattleCombatantState = BattleCombatantState.new()
	result.configure(stats, [health], 0)
	return result
