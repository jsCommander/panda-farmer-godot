class_name CampaignData extends BaseGameData

# --- Constants ---

const REFIT_PRICE: int = 100

const LIBRARY_ENTRY_ID: String = "abyss_boss"
const LIEUTENANTS: int = 3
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
var recipes: Array[String] = []
var first_landing: bool = true
var ship_level: int = 0
var stock: Dictionary[String, int] = {}
var ore: int:
	get: return stock.get("ore_0", 0)
	set(value): stock["ore_0"] = value
var essence: int:
	get: return stock.get("essence_3", 0)
	set(value): stock["essence_3"] = value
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
	return LIBRARY_TEMPLATE.equipment_reward_ids.has(item_id)


func is_library_shop_reward(skill_id: String) -> bool:
	return LIBRARY_TEMPLATE.skill_reward_ids.has(skill_id)


func scale_library_pet(skill: SkillData) -> SkillData:
	if library_difficulty <= 1 or not skill.has_pet() or not is_library_shop_reward(skill.id):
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


func ensure_library(progress: Dictionary[String, QuestionProgress], items: Dictionary, skills: Dictionary) -> bool:
	if library_zone != null or not is_library_available():
		return false
	var source_zones: Array[ZoneData] = _library_source_zones()
	if source_zones.size() < LIBRARY_GENERATOR.HALL_COUNT:
		return false
	_generate_library(source_zones, progress, items, skills)
	return true


func finish_library_cycle(progress: Dictionary[String, QuestionProgress], items: Dictionary, skills: Dictionary) -> void:
	assert(library_zone != null, "A Library cycle must exist before it can rewind.")
	var keeper: CampaignLevelData = library_zone.levels.back()
	assert(keeper.id == LIBRARY_KEEPER_ID, "The generated Library must end with the Keeper.")
	unlock_reward(keeper.reward)
	library_difficulty = mini(library_difficulty + 1, Constants.MAX_PROGRESSION_COUNTER)
	_generate_library(_library_source_zones(), progress, items, skills)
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
	var zone: ZoneData = zone_for_level(level.id)
	if zone == null:
		return result
	if zone == library_zone:
		topics.append(zone.levels.back().topic)
	for source: CampaignLevelData in zone.levels:
		var review: ZoneData = review_zone_for_hall(source)
		if review != null:
			_add_vocabulary(review, topics)
	if zone != library_zone:
		_add_vocabulary(zone, topics)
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
	result.recipes = recipes.duplicate()
	result.first_landing = first_landing
	result.ship_level = ship_level
	result.stock = stock.duplicate()
	result.level_ratings = level_ratings.duplicate()
	result.last_level_id = last_level_id
	return result


func restore(data: Dictionary, items: Dictionary, skills: Dictionary,
		player: PlayerData, enemy_ids: Array[String], legacy_library: Dictionary = {}) -> void:
	var zone_ids: Array[String] = []
	for zone: ZoneData in zones:
		zone_ids.append(zone.id)
	encountered_enemy_ids = SaveUtils.known_ids(data.get("encountered_enemy_ids", encountered_enemy_ids), enemy_ids)
	unlocked_item_ids = SaveUtils.known_ids(data.get("unlocked_item_ids", unlocked_item_ids), items)
	owned_item_ids = SaveUtils.known_ids(data.get("owned_item_ids", owned_item_ids), items)
	unlocked_skill_ids = SaveUtils.known_skill_ids(data.get("unlocked_skill_ids", unlocked_skill_ids), skills)
	owned_skill_ids = SaveUtils.known_skill_ids(data.get("owned_skill_ids", owned_skill_ids), skills)
	# Старые сохранения уже открывали карту и не требовали ремонта.
	var pending: Variant = data.get("first_landing", data.is_empty())
	first_landing = pending is bool and pending
	ship_level = SaveUtils.safe_int(data.get("ship_level"), 0 if first_landing else 2, 0, 2)
	for starter: String in Crafting.STARTERS:
		if starter not in owned_skill_ids:
			owned_skill_ids.append(starter)
		if starter not in unlocked_skill_ids:
			unlocked_skill_ids.append(starter)
	stock.clear()
	var materials: Dictionary = SaveUtils.dictionary(data.get("stock"))
	for i: int in Crafting.REGIONS.size():
		for key: String in Crafting.materials(i):
			if materials.has(key):
				stock[key] = SaveUtils.safe_int(materials[key], 0, 0, Constants.MAX_PROGRESSION_COUNTER)
	if not data.has("stock"):
		ore = SaveUtils.safe_int(data.get("ore"), 0, 0, Constants.MAX_PROGRESSION_COUNTER)
		essence = SaveUtils.safe_int(data.get("essence"), 0, 0, Constants.MAX_PROGRESSION_COUNTER)
	recipes.clear()
	var saved: Variant = data.get("recipes", [])
	if saved is Array:
		for entry: Variant in saved:
			if entry is String and not Crafting.zone_id(entry).is_empty() and entry not in recipes:
				recipes.append(entry)
	for slot: EquipmentSlotData in player.equipment_slots:
		var item: ItemData = items.get(slot.item_id) as ItemData
		if item != null and item.slot == slot.kind and not owned_item_ids.has(slot.item_id):
			owned_item_ids.append(slot.item_id)
	for slot: SkillSlotData in player.skill_slots:
		if slot.skill == null:
			continue
		unlock_reward(slot.skill)
		if not owned_skill_ids.has(slot.skill.id):
			owned_skill_ids.append(slot.skill.id)
	var defaults: Dictionary[String, Constants.LevelState] = level_ratings.duplicate()
	var ratings: Dictionary = SaveUtils.dictionary(data.get("level_ratings", defaults))
	level_ratings.clear()
	for level: CampaignLevelData in all_levels():
		level_ratings[level.id] = SaveUtils.safe_int(ratings.get(level.id),
			defaults.get(level.id, Constants.LevelState.UNLOCKED),
			Constants.LevelState.UNLOCKED, Constants.LevelState.GOLD) as Constants.LevelState
	_restore_library(SaveUtils.dictionary(data.get("time_library", legacy_library)), items, skills)
	var visitable_zones: Array[String] = zone_ids.duplicate()
	if library_zone != null:
		visitable_zones.append(library_zone.id)
	visited_zone_ids = SaveUtils.known_ids(data.get("visited_zone_ids", visited_zone_ids), visitable_zones)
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
		"first_landing": first_landing, "ship_level": ship_level,
		"recipes": recipes.duplicate(), "stock": stock.duplicate(),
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
		data["time_library"] = {"difficulty": library_difficulty, "bosses": library_boss_ids(),
			"keeper_reward_id": library_zone.levels.back().reward_id, "level_ratings": library_ratings}
	return data


func aboard(smith: bool) -> bool:
	return ship_level >= (2 if smith else 1) and level_state("forest_verbs" if smith else "forest_nouns") >= Constants.LevelState.COMPLETED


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


func unlock_reward(reward: BaseGameData) -> void:
	if reward == null:
		return
	var unlocks: Array[String] = unlocked_item_ids if reward is ItemData else unlocked_skill_ids
	if not unlocks.has(reward.id):
		unlocks.append(reward.id)


func is_content_unlocked(content: BaseGameData) -> bool:
	if content is ItemData:
		return unlocked_item_ids.has(content.id) or owned_item_ids.has(content.id)
	if content is SkillData:
		return unlocked_skill_ids.has(content.id) or owned_skill_ids.has(content.id)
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
	if zone.levels.back().id == level_id and not is_zone_completed(zone) and defeated_lieutenants(zone) < LIEUTENANTS:
		return Constants.LevelState.LOCKED
	return level_ratings.get(level_id, Constants.LevelState.UNLOCKED)


func defeated_lieutenants(zone: ZoneData) -> int:
	var total: int = 0
	for i: int in LIEUTENANTS:
		total += int(level_ratings.get(zone.levels[i].id, Constants.LevelState.UNLOCKED) >= Constants.LevelState.COMPLETED)
	return total


func is_zone_completed(zone: ZoneData) -> bool:
	if zone == null:
		return false
	return level_ratings.get(zone.levels.back().id, Constants.LevelState.UNLOCKED) >= Constants.LevelState.COMPLETED


# --- Private ---

func _add_vocabulary(zone: ZoneData, topics: Array[LearningTopic]) -> void:
	for source: CampaignLevelData in zone.levels:
		if not source.is_boss:
			var topic: LearningTopic = learning_topic(source)
			if topic != null and Constants.LearningTag.MATH not in topic.tags:
				topics.append(topic)

func _library_source_zones() -> Array[ZoneData]:
	return zones.filter(func(zone: ZoneData) -> bool: return is_zone_completed(zone) and has_zone_lessons(zone))


func _generate_library(source_zones: Array[ZoneData], progress: Dictionary[String, QuestionProgress],
		items: Dictionary, skills: Dictionary) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	_library_bosses = LIBRARY_GENERATOR.draw_bosses(
		source_zones, learning_course, progress, rng, library_boss_ids())
	var reward: BaseGameData = _choose_keeper_reward(rng, items, skills)
	library_zone = LIBRARY_GENERATOR.build_zone(LIBRARY_TEMPLATE, LIBRARY_GUARDIAN, _library_bosses, reward,
		library_difficulty, learning_course)
	for level: CampaignLevelData in library_zone.levels:
		level_ratings.erase(level.id)


func _choose_keeper_reward(rng: RandomNumberGenerator, items: Dictionary, skills: Dictionary,
		saved_id: String = "") -> BaseGameData:
	var locked: Array[String] = []
	for item_id: String in LIBRARY_TEMPLATE.equipment_reward_ids:
		if items.has(item_id) and not unlocked_item_ids.has(item_id) and not owned_item_ids.has(item_id):
			locked.append(item_id)
	for skill_id: String in LIBRARY_TEMPLATE.skill_reward_ids:
		if skills.has(skill_id) and not unlocked_skill_ids.has(skill_id) and not owned_skill_ids.has(skill_id):
			locked.append(skill_id)
	if locked.is_empty():
		return null
	var chosen_id: String = saved_id if locked.has(saved_id) else locked[rng.randi_range(0, locked.size() - 1)]
	var catalog: Dictionary = items if is_keeper_reward(chosen_id) else skills
	return catalog.get(chosen_id) as BaseGameData


func _restore_library(data: Dictionary, items: Dictionary, skills: Dictionary) -> void:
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
	for boss_id: String in ids:
		_library_bosses.append(level_by_id(boss_id))
	var reward_id: Variant = data.get("keeper_reward_id")
	var reward: BaseGameData = _choose_keeper_reward(RandomNumberGenerator.new(), items, skills,
		reward_id if reward_id is String else "")
	library_zone = LIBRARY_GENERATOR.build_zone(LIBRARY_TEMPLATE, LIBRARY_GUARDIAN, _library_bosses, reward,
		library_difficulty, learning_course)
	var ratings: Dictionary = SaveUtils.dictionary(data.get("level_ratings"))
	var cleared: Array[String] = SaveUtils.known_ids(data.get("cleared"), ids)
	var gold: Array[String] = SaveUtils.known_ids(data.get("gold"), cleared)
	for index: int in _library_bosses.size():
		var hall_id: String = library_zone.levels[index].id
		var legacy: Constants.LevelState = Constants.LevelState.UNLOCKED
		if cleared.has(ids[index]):
			legacy = Constants.LevelState.GOLD if gold.has(ids[index]) else Constants.LevelState.COMPLETED
		var rating: int = SaveUtils.safe_int(ratings.get(hall_id), legacy, Constants.LevelState.UNLOCKED, Constants.LevelState.GOLD)
		if rating < Constants.LevelState.COMPLETED:
			break
		level_ratings[hall_id] = rating as Constants.LevelState
