extends RefCounted

# --- Constants ---

const HALL_COUNT: int = 5
const OLD_BOSS_MIN_HEALTH: int = 100
const INITIAL_HEALTH_MULTIPLIER: float = 1.25
const HEALTH_GROWTH: float = 1.12
const ATTACK_GROWTH: float = 1.05

# --- Public ---

static func build_zone(template: ZoneData, guardian: EnemyData, bosses: Array[CampaignLevelData],
		reward: BaseGameData, difficulty: int, course: LearningCourse) -> ZoneData:
	var zone: ZoneData = template.duplicate()
	var keeper_template: CampaignLevelData = template.levels.back()
	zone.levels = []
	for index: int in bosses.size():
		var source: CampaignLevelData = bosses[index]
		var hall: CampaignLevelData = CampaignLevelData.new()
		hall.id = "time_library_hall_%d" % (index + 1)
		hall.display_name = source.display_name
		hall.is_boss = true
		hall.battle_path = source.battle_path
		hall.battle_builder = _scale_battle.bind(guardian, difficulty, keeper_template.battle_path)
		hall.enemy_health_multiplier = source.enemy_health_multiplier
		hall.enemy_attack_multiplier = source.enemy_attack_multiplier
		_scale_level(hall, difficulty)
		zone.levels.append(hall)
	var keeper: CampaignLevelData = keeper_template.duplicate()
	var tier: int = 1 if difficulty <= 3 else (2 if difficulty <= 7 else 3)
	keeper.topic = course.topics["%s_library_%d" % [course.id, tier]]
	keeper.reward = reward
	keeper.battle_builder = _scale_battle.bind(guardian, difficulty, "")
	_scale_level(keeper, difficulty)
	zone.levels.append(keeper)
	return zone


static func scale_pet_skill(skill: SkillData, difficulty: int) -> SkillData:
	var scaled: SkillData = skill.duplicate()
	var attack_factor: float = _cycle_multiplier(HEALTH_GROWTH, difficulty)
	var survival_factor: float = _cycle_multiplier(ATTACK_GROWTH, difficulty)
	scaled.pet = skill.pet.scaled_for_battle(attack_factor, survival_factor)
	return scaled


static func draw_bosses(zones: Array[ZoneData], course: LearningCourse, progress: Dictionary[String, QuestionProgress],
		rng: RandomNumberGenerator, previous: Array[String]) -> Array[CampaignLevelData]:
	var candidates: Array[CampaignLevelData] = []
	var weights: PackedFloat32Array = PackedFloat32Array()
	for zone: ZoneData in zones:
		var error_rate: float = 0.0
		var boss: CampaignLevelData
		for level: CampaignLevelData in zone.levels:
			if level.is_boss:
				boss = level
			else:
				var topic: LearningTopic = course.topic_for(level.topic)
				var shown: int = 0
				var correct: int = 0
				for question: LearningQuestion in topic.questions:
					var history: QuestionProgress = progress.get(question.id)
					if history != null:
						shown += history.shown_count
						correct += history.correct_count
				if shown > 0:
					error_rate = maxf(error_rate, 1.0 - float(correct) / shown)
		if boss != null:
			candidates.append(boss)
			weights.append(1.0 + error_rate)
	var count: int = mini(HALL_COUNT, candidates.size())
	var result: Array[CampaignLevelData] = []
	for pick: int in count:
		if pick == count - 1 and result.all(func(level: CampaignLevelData) -> bool: return previous.has(level.id)) \
				and candidates.any(func(level: CampaignLevelData) -> bool: return not previous.has(level.id)):
			for index: int in candidates.size():
				if previous.has(candidates[index].id):
					weights[index] = 0.0
		var index: int = rng.rand_weighted(weights)
		result.append(candidates[index])
		candidates.remove_at(index)
		weights.remove_at(index)
	return result


# --- Private ---

static func _scale_level(data: CampaignLevelData, difficulty: int) -> void:
	data.enemy_health_multiplier *= INITIAL_HEALTH_MULTIPLIER * _cycle_multiplier(HEALTH_GROWTH, difficulty)
	data.enemy_attack_multiplier *= _cycle_multiplier(ATTACK_GROWTH, difficulty)


static func _scale_battle(source: BattleContent, guardian: EnemyData, difficulty: int, keeper_path: String) -> BattleContent:
	var keeper: bool = keeper_path.is_empty()
	var battle: BattleContent = BattleContent.new()
	var library_battle: BattleContent = source if keeper else load(keeper_path) as BattleContent
	assert(library_battle != null, "The Library needs the Keeper's authored battle background.")
	battle.background_texture = library_battle.background_texture
	for index: int in source.waves.size():
		battle.waves.append(_scaled_wave(source.waves[index], keeper, guardian, index, difficulty))
	return battle


static func _cycle_multiplier(rate: float, difficulty: int) -> float:
	return minf(pow(rate, difficulty - 1), Constants.MAX_COMBAT_SCALING)


static func _scaled_wave(source: BattleWaveData, keeper: bool, guardian: EnemyData,
		index: int, difficulty: int) -> BattleWaveData:
	var result: BattleWaveData = BattleWaveData.new()
	for original: EnemyData in source.enemies:
		var enemy: EnemyData = original.duplicate()
		if not keeper and enemy.role == Constants.EnemyRole.BOSS:
			enemy.max_health = maxi(enemy.max_health, OLD_BOSS_MIN_HEALTH)
		enemy.strength += 2
		enemy.magic += 2
		enemy.physical_defense += 1
		enemy.magic_defense += 1
		if not keeper:
			enemy.tint = Color(0.82, 0.64, 1.0)
			if enemy.role == Constants.EnemyRole.BOSS:
				enemy.display_name = "Эхо: " + original.display_name
		result.enemies.append(enemy)
	var capacity: int = Constants.MAX_BOSS_ENEMIES if source.boss() != null else Constants.MAX_ENEMIES
	if not keeper and difficulty >= 4 and result.enemies.size() < capacity \
			and index % (3 if difficulty < 8 else 2) == 0:
		var reinforcement: EnemyData = guardian.duplicate()
		reinforcement.magic += 2
		result.enemies.append(reinforcement)
	return result
