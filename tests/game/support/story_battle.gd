class_name StoryBattle extends RefCounted

# --- Public ---

static func enemy(health: int = 50, strength: int = 1) -> EnemyData:
	var result: EnemyData = preload("res://game_data/enemy/forest_goblin.tres").duplicate() as EnemyData
	result.max_health = health
	result.strength = strength
	result.magic = 1
	result.physical_defense = 0
	result.magic_defense = 0
	result.skills = [preload("res://game_data/skill/basic_attack.tres")]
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


static func poison_attack() -> SkillData:
	var result: SkillData = preload("res://game_data/skill/monsters/poison_spines.tres").duplicate() as SkillData
	result.ranged = true
	var poison: SkillEffectData = result.effects[1].duplicate() as SkillEffectData
	poison.magnitude = 1.0
	poison.particle_scene = preload("res://components/effects/particles/rising_particles.tscn")
	poison.particle_texture = preload("res://assets/battle/effects/particles/poison_bubble.png")
	result.effects = [result.effects[0], poison]
	result.cast_scene = preload("res://components/effects/particles/projectile_particles.tscn")
	result.cast_texture = poison.particle_texture
	result.hit_texture = poison.particle_texture
	result.after_hit_scene = null
	return result


static func actor(health: int, strength: int, defense: int = 0) -> BattleCombatantState:
	var stats: CharacterData = CharacterData.new()
	stats.max_health = health
	stats.strength = strength
	stats.physical_defense = defense
	var result: BattleCombatantState = BattleCombatantState.new()
	result.configure(stats, [health], 0)
	return result
