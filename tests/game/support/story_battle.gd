class_name StoryBattle extends RefCounted

# --- Public ---

static func enemy(health: int = 50, strength: int = 1) -> EnemyData:
	var result: EnemyData = preload("res://game_data/enemy/forest_goblin.tres").duplicate() as EnemyData
	result.max_health = health
	result.strength = strength
	result.magic = 1
	result.physical_defense = 0
	result.magic_defense = 0
	result.money_reward = 1
	result.skills = [preload("res://game_data/skill/basic_attack.tres")]
	return result


static func wave(enemies: Array[EnemyData]) -> BattleWaveData:
	var result: BattleWaveData = BattleWaveData.new()
	result.enemies = enemies
	return result


static func level(waves: Array[BattleWaveData]) -> CampaignLevelData:
	var result: CampaignLevelData = preload("res://game_data/campaign/levels/forest_nouns.tres").duplicate() as CampaignLevelData
	set_waves(result, waves)
	return result


static func set_waves(level_data: CampaignLevelData, waves: Array[BattleWaveData]) -> void:
	# Сценарий задаёт итоговые характеристики противников напрямую.
	var battle: BattleContent = level_data.battle.duplicate() as BattleContent
	battle.waves = waves
	battle.victory_coins = 0
	level_data.battle = battle


static func training() -> CampaignLevelData:
	return level([wave([enemy()])])


static func attacking_summon(source: SkillData) -> SkillData:
	var result: SkillData = source.duplicate() as SkillData
	result.pet = source.pet.duplicate() as PetData
	result.pet.actor = source.pet.actor.duplicate() as EnemyData
	result.pet.actor.max_health = 11
	result.pet.actor.strength = 3
	result.pet.actor.magic = 4
	result.pet.actor.physical_defense = 2
	result.pet.actor.magic_defense = 1
	result.pet.actor.skills = [preload("res://game_data/skill/basic_attack.tres")]
	return result


static func poison_attack() -> SkillData:
	var result: SkillData = preload("res://game_data/skill/monsters/poison_spines.tres").duplicate() as SkillData
	result.ranged = true
	var poison: SkillEffectData = result.effects[1].duplicate() as SkillEffectData
	# Explicit periodic fixture, independent of the catalog's vulnerability attack.
	poison.kind = SkillEffectData.Kind.POISON
	result.elemental_hit = false
	poison.damage_multiplier = 1.0
	poison.particle_scene = preload("res://components/effects/particles/rising_particles.tscn")
	poison.particle_texture = preload("res://assets/images/effects/particles/poison_bubble.png")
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
