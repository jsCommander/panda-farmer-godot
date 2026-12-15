class_name CampaignData extends BaseGameData

# --- Constants ---

const LIBRARY_ENTRY_ID: String = "abyss_boss"
const LIBRARY_KEEPER_ID: String = "time_library_keeper"
const LIBRARY_TEMPLATE: ZoneData = preload("res://game_data/campaign/time_library.tres")
const LIBRARY_GUARDIAN: EnemyData = preload("res://game_data/enemy/time_library/binding.tres")
const LIBRARY_GENERATOR: GDScript = preload("res://globals/time_library_generator.gd")

# --- Exports ---

@export var title: String
@export var zones: Array[ZoneData] = []

@export var visited_zone_ids: Array[String] = []
@export var pending_zone_reveal_ids: Array[String] = []
@export var encountered_enemy_ids: Array[String] = []
@export var unlocked_item_ids: Array[String] = []
@export var owned_item_ids: Array[String] = []
@export var unlocked_skill_ids: Array[String] = []
@export var owned_skill_ids: Array[String] = []
@export var level_ratings: Dictionary[String, Constants.LevelState] = {}
@export var last_level_id: String = ""

# --- State ---

var learning_course: LearningCourse = LearningCourse.new()
var library_zone: ZoneData
var library_difficulty: int = 1
var _library_bosses: Array[CampaignLevelData] = []

# --- Public ---

func all_levels() -> Array[CampaignLevelData]:
	var result: Array[CampaignLevelData] = []
	for zone: ZoneData in zones:
		result.append_array(zone.levels)
	return result


func learning_topic(level: CampaignLevelData) -> LearningTopic:
	return learning_course.topic_for(level.topic)


func zone_by_id(zone_id: String) -> ZoneData:
	if library_zone != null and library_zone.id == zone_id:
		return library_zone
	for zone: ZoneData in zones:
		if zone.id == zone_id:
			return zone
	return null


func zone_for_level(level_id: String) -> ZoneData:
	if library_zone != null and library_zone.level_by_id(level_id) != null:
		return library_zone
	for zone: ZoneData in zones:
		if zone.level_by_id(level_id) != null:
			return zone
	return null


func level_by_id(level_id: String) -> CampaignLevelData:
	var zone: ZoneData = zone_for_level(level_id)
	return zone.level_by_id(level_id) if zone != null else null


func is_zone_available(zone: ZoneData) -> bool:
	if zone == null:
		return false
	return is_library_available() if zone == library_zone else is_zone_unlocked(zones.find(zone))


func is_library_available() -> bool:
	return level_ratings.get(LIBRARY_ENTRY_ID, Constants.LevelState.UNLOCKED) >= Constants.LevelState.COMPLETED \
		and is_level_unlocked(LIBRARY_ENTRY_ID)


func is_keeper_reward(item_id: String) -> bool:
	return LIBRARY_TEMPLATE.equipment_rewards.any(func(item: ItemData) -> bool: return item.id == item_id)


func is_library_shop_reward(skill_id: String) -> bool:
	return LIBRARY_TEMPLATE.skill_rewards.any(func(card: SkillData) -> bool: return card.id == skill_id)


func scale_library_pet(skill: SkillData) -> SkillData:
	if library_difficulty <= 1 or skill.pet == null or not is_library_shop_reward(skill.id):
		return skill
	return LIBRARY_GENERATOR.scale_pet_skill(skill, library_difficulty)


func library_boss_ids() -> Array[String]:
	var result: Array[String] = []
	for boss: CampaignLevelData in _library_bosses:
		result.append(boss.id)
	return result


func review_zone_for_hall(level: CampaignLevelData) -> ZoneData:
	if library_zone == null:
		return null
	var index: int = library_zone.levels.find(level)
	if index < 0 or index >= _library_bosses.size():
		return null
	return zone_for_level(_library_bosses[index].id)


func ensure_library(progress: Dictionary[String, QuestionProgress]) -> bool:
	if library_zone != null or not is_library_available():
		return false
	var source_zones: Array[ZoneData] = _library_source_zones()
	if source_zones.size() < LIBRARY_GENERATOR.HALL_COUNT:
		return false
	_generate_library(source_zones, progress)
	return true


func finish_library_cycle(progress: Dictionary[String, QuestionProgress]) -> void:
	assert(library_zone != null, "A Library cycle must exist before it can rewind.")
	var keeper: CampaignLevelData = library_zone.levels.back()
	assert(keeper.id == LIBRARY_KEEPER_ID, "The generated Library must end with the Keeper.")
	var reward: BaseGameData = keeper.reward
	if reward != null and not is_content_unlocked(reward):
		var unlocks: Array[String] = unlocked_item_ids if reward is ItemData else unlocked_skill_ids
		unlocks.append(reward.id)
	library_difficulty = mini(library_difficulty + 1, Constants.MAX_PROGRESSION_COUNTER)
	_generate_library(_library_source_zones(), progress)
	last_level_id = LIBRARY_ENTRY_ID


func has_zone_lessons(zone: ZoneData) -> bool:
	for level: CampaignLevelData in zone.levels:
		if not level.is_boss and learning_topic(level) == null:
			return false
	return true


func learning_questions(level: CampaignLevelData) -> Dictionary[LearningQuestion, LearningTopic]:
	var result: Dictionary[LearningQuestion, LearningTopic] = {}
	if level == null:
		return result
	var topics: Array[LearningTopic] = []
	if not level.is_boss or level.topic != null:
		var topic: LearningTopic = learning_topic(level)
		if topic != null:
			topics.append(topic)
	else:
		var zone: ZoneData = review_zone_for_hall(level)
		if zone == null:
			zone = zone_for_level(level.id)
		if zone != null:
			for source: CampaignLevelData in zone.levels:
				if source != null and not source.is_boss:
					var topic: LearningTopic = learning_topic(source)
					if topic != null:
						topics.append(topic)
	var seen: Dictionary[String, bool] = {}
	for topic: LearningTopic in topics:
		for question: LearningQuestion in topic.questions:
			if question != null and not seen.has(question.id):
				seen[question.id] = true
				result[question] = topic
	return result


func create_state() -> CampaignData:
	var result: CampaignData = CampaignData.new()
	result.id = id
	result.title = title
	result.zones = zones.duplicate()
	result.learning_course = learning_course
	result.library_zone = library_zone
	result.library_difficulty = library_difficulty
	result._library_bosses = _library_bosses.duplicate()
	result.visited_zone_ids = visited_zone_ids.duplicate()
	result.pending_zone_reveal_ids = pending_zone_reveal_ids.duplicate()
	result.encountered_enemy_ids = encountered_enemy_ids.duplicate()
	result.unlocked_item_ids = unlocked_item_ids.duplicate()
	result.owned_item_ids = owned_item_ids.duplicate()
	result.unlocked_skill_ids = unlocked_skill_ids.duplicate()
	result.owned_skill_ids = owned_skill_ids.duplicate()
	result.level_ratings = level_ratings.duplicate()
	result.last_level_id = last_level_id
	return result


func restore(data: Dictionary, items: Dictionary[String, ItemData], skills: Dictionary[String, SkillData],
		player: PlayerData, enemies: Dictionary[String, EnemyData], legacy_library: Dictionary = {}) -> void:
	var zone_ids: Array[String] = []
	for zone: ZoneData in zones:
		zone_ids.append(zone.id)
	var skill_ids: Array[String] = []
	for skill: SkillData in skills.values():
		if skill.slot != null or skill.ordinary_attack:
			skill_ids.append(skill.id)
	encountered_enemy_ids = SaveUtils.known_ids(data.get("encountered_enemy_ids", encountered_enemy_ids), enemies.keys())
	unlocked_item_ids = SaveUtils.known_ids(data.get("unlocked_item_ids", unlocked_item_ids), items.keys())
	owned_item_ids = SaveUtils.known_ids(data.get("owned_item_ids", owned_item_ids), items.keys())
	unlocked_skill_ids = SaveUtils.known_ids(data.get("unlocked_skill_ids", unlocked_skill_ids), skill_ids)
	owned_skill_ids = SaveUtils.known_ids(data.get("owned_skill_ids", owned_skill_ids), skill_ids)
	for slot: EquipmentSlotData in player.equipment_slots:
		if items.has(slot.item_id) and items[slot.item_id].slot == slot.kind and not owned_item_ids.has(slot.item_id):
			owned_item_ids.append(slot.item_id)
	for slot: SkillSlotData in player.skill_slots:
		if slot.skill != null and slot.accepts(slot.skill) and not owned_skill_ids.has(slot.skill.id):
			owned_skill_ids.append(slot.skill.id)
	for skill: SkillData in skills.values():
		if not is_library_shop_reward(skill.id) and (skill.ordinary_attack or skill.slot != null) \
				and ProgressionUtils.requirement(skill, self).is_empty() \
				and not owned_skill_ids.has(skill.id):
			owned_skill_ids.append(skill.id)
	var defaults: Dictionary[String, Constants.LevelState] = level_ratings.duplicate()
	var ratings: Dictionary = SaveUtils.dictionary(data.get("level_ratings", defaults))
	level_ratings.clear()
	for level: CampaignLevelData in all_levels():
		level_ratings[level.id] = SaveUtils.safe_int(ratings.get(level.id),
			defaults.get(level.id, Constants.LevelState.UNLOCKED),
			Constants.LevelState.UNLOCKED, Constants.LevelState.GOLD) as Constants.LevelState
	_restore_library(SaveUtils.dictionary(data.get("time_library", legacy_library)))
	var visitable_zones: Array[String] = zone_ids.duplicate()
	if library_zone != null:
		visitable_zones.append(library_zone.id)
	visited_zone_ids = SaveUtils.known_ids(data.get("visited_zone_ids", visited_zone_ids), visitable_zones)
	refresh_unlocks(items, skills)
	# Optional in older saves: only newly earned unlocks need a presentation.
	pending_zone_reveal_ids = SaveUtils.known_ids(data.get("pending_zone_reveal_ids", []), zone_ids)
	pending_zone_reveal_ids = pending_zone_reveal_ids.filter(func(zone_id: String) -> bool:
		return zone_ids.find(zone_id) > 0 and is_zone_unlocked(zone_ids.find(zone_id)))
	var saved_level: Variant = data.get("last_level_id", last_level_id)
	last_level_id = saved_level if saved_level is String and level_by_id(saved_level) != null else ""
	if last_level_id.is_empty() and not zones.is_empty() and not zones[0].levels.is_empty():
		last_level_id = zones[0].levels[0].id


func serialize() -> Dictionary:
	var ratings: Dictionary[String, Constants.LevelState] = level_ratings.duplicate()
	var data: Dictionary = {"id": id, "visited_zone_ids": visited_zone_ids.duplicate(),
		"pending_zone_reveal_ids": pending_zone_reveal_ids.duplicate(),
		"encountered_enemy_ids": encountered_enemy_ids.duplicate(),
		"unlocked_item_ids": unlocked_item_ids.duplicate(), "owned_item_ids": owned_item_ids.duplicate(),
		"unlocked_skill_ids": unlocked_skill_ids.duplicate(), "owned_skill_ids": owned_skill_ids.duplicate(),
		"level_ratings": ratings, "last_level_id": last_level_id}
	if library_zone != null:
		var library_ratings: Dictionary[String, Constants.LevelState] = {}
		for level: CampaignLevelData in library_zone.levels:
			if ratings.has(level.id):
				library_ratings[level.id] = ratings[level.id]
				ratings.erase(level.id)
		var reward: BaseGameData = library_zone.levels.back().reward
		data["time_library"] = {"difficulty": library_difficulty, "bosses": library_boss_ids(),
			"keeper_reward_id": reward.id if reward != null else "", "level_ratings": library_ratings}
	return data


func record_level_result(level_id: String, rating: Constants.LevelState) -> void:
	var locked_zones: Array[int] = []
	for index: int in range(1, zones.size()):
		if not is_zone_unlocked(index):
			locked_zones.append(index)
	level_ratings[level_id] = CampaignBalance.best_rating(
		level_ratings.get(level_id, Constants.LevelState.UNLOCKED), rating)
	last_level_id = level_id
	for index: int in locked_zones:
		if is_zone_unlocked(index):
			pending_zone_reveal_ids.append(zones[index].id)


func refresh_unlocks(items: Dictionary[String, ItemData], skills: Dictionary[String, SkillData]) -> void:
	for item: ItemData in items.values():
		if CampaignBalance.is_content_unlocked(item, self, owned_item_ids.has(item.id)) and not unlocked_item_ids.has(item.id):
			unlocked_item_ids.append(item.id)
	for skill: SkillData in skills.values():
		if skill.slot == null and not skill.ordinary_attack:
			continue
		if CampaignBalance.is_content_unlocked(skill, self, owned_skill_ids.has(skill.id)) and not unlocked_skill_ids.has(skill.id):
			unlocked_skill_ids.append(skill.id)


func is_content_unlocked(content: BaseGameData) -> bool:
	if content is ItemData:
		return unlocked_item_ids.has(content.id)
	if content is SkillData:
		return unlocked_skill_ids.has(content.id)
	return false


func is_zone_unlocked(index: int) -> bool:
	return CampaignBalance.is_zone_unlocked(index, zones, level_ratings) and has_zone_lessons(zones[index])


func completed_levels(zone: ZoneData) -> int:
	return CampaignBalance.completed_levels(zone, level_ratings)


func incomplete_zone_before(index: int) -> ZoneData:
	return CampaignBalance.incomplete_zone_before(index, zones, level_ratings)


func is_level_unlocked(id_to_find: String) -> bool:
	return level_state(id_to_find) != Constants.LevelState.LOCKED


func level_state(level_id: String) -> Constants.LevelState:
	var zone: ZoneData = zone_for_level(level_id)
	if not is_zone_available(zone):
		return Constants.LevelState.LOCKED
	return CampaignBalance.level_state(level_id, zone, level_ratings)


func is_zone_completed(zone: ZoneData) -> bool:
	if zone == null:
		return false
	for level: CampaignLevelData in zone.levels:
		if level.is_boss and level_ratings.get(level.id, Constants.LevelState.UNLOCKED) >= Constants.LevelState.COMPLETED:
			return true
	return false


# --- Private ---

func _library_source_zones() -> Array[ZoneData]:
	return zones.filter(func(zone: ZoneData) -> bool: return is_zone_completed(zone) and has_zone_lessons(zone))


func _generate_library(source_zones: Array[ZoneData], progress: Dictionary[String, QuestionProgress]) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	_library_bosses = LIBRARY_GENERATOR.draw_bosses(
		source_zones, learning_course, progress, rng, library_boss_ids())
	var reward: BaseGameData = _choose_keeper_reward(rng)
	library_zone = LIBRARY_GENERATOR.build_zone(LIBRARY_TEMPLATE, LIBRARY_GUARDIAN, _library_bosses, reward,
		library_difficulty, learning_course)
	for level: CampaignLevelData in library_zone.levels:
		level_ratings.erase(level.id)


func _choose_keeper_reward(rng: RandomNumberGenerator, saved_id: String = "") -> BaseGameData:
	var locked: Array[BaseGameData] = []
	for item: ItemData in LIBRARY_TEMPLATE.equipment_rewards:
		if not CampaignBalance.is_content_unlocked(item, self, owned_item_ids.has(item.id)):
			locked.append(item)
	for skill: SkillData in LIBRARY_TEMPLATE.skill_rewards:
		if not CampaignBalance.is_content_unlocked(skill, self, owned_skill_ids.has(skill.id)):
			locked.append(skill)
	for reward: BaseGameData in locked:
		if reward.id == saved_id:
			return reward
	return null if locked.is_empty() else locked[rng.randi_range(0, locked.size() - 1)]


func _restore_library(data: Dictionary) -> void:
	library_zone = null
	_library_bosses.clear()
	library_difficulty = SaveUtils.safe_int(data.get("difficulty"), 1, 1, Constants.MAX_PROGRESSION_COUNTER)
	if not is_library_available():
		return
	var completed: Array[String] = []
	for zone: ZoneData in _library_source_zones():
		for level: CampaignLevelData in zone.levels:
			if level.is_boss and level_ratings[level.id] >= Constants.LevelState.COMPLETED:
				completed.append(level.id)
	var ids: Array[String] = SaveUtils.known_ids(data.get("bosses"), completed)
	if ids.size() != LIBRARY_GENERATOR.HALL_COUNT:
		return
	for id: String in ids:
		_library_bosses.append(level_by_id(id))
	var reward_id: Variant = data.get("keeper_reward_id")
	var reward: BaseGameData = _choose_keeper_reward(RandomNumberGenerator.new(),
		reward_id if reward_id is String else "")
	library_zone = LIBRARY_GENERATOR.build_zone(LIBRARY_TEMPLATE, LIBRARY_GUARDIAN, _library_bosses, reward,
		library_difficulty, learning_course)
	var ratings: Dictionary = SaveUtils.dictionary(data.get("level_ratings"))
	var cleared: Array[String] = SaveUtils.known_ids(data.get("cleared"), ids)
	var gold: Array[String] = SaveUtils.known_ids(data.get("gold"), cleared)
	for index: int in _library_bosses.size():
		var id: String = library_zone.levels[index].id
		var legacy: Constants.LevelState = Constants.LevelState.UNLOCKED
		if cleared.has(ids[index]):
			legacy = Constants.LevelState.GOLD if gold.has(ids[index]) else Constants.LevelState.COMPLETED
		var rating: int = SaveUtils.safe_int(ratings.get(id), legacy, Constants.LevelState.UNLOCKED, Constants.LevelState.GOLD)
		if rating < Constants.LevelState.COMPLETED:
			break
		level_ratings[id] = rating as Constants.LevelState
