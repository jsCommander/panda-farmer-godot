class_name CampaignData extends BaseGameData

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

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if zones.is_empty():
		errors.append("Campaign must contain zones.")
	var ids: Dictionary[String, bool] = {}
	var level_ids: Dictionary[String, bool] = {}
	var unlocks: Dictionary[String, bool] = {}
	for zone: ZoneData in zones:
		if zone == null or zone.id.is_empty():
			errors.append("Zone requires an id.")
			continue
		if ids.has(zone.id):
			errors.append("Duplicate zone: %s" % zone.id)
		ids[zone.id] = true
		if zone.particle_texture == null:
			errors.append("Zone requires a reveal particle texture: %s" % zone.id)
		if zone.levels.is_empty():
			errors.append("Zone requires levels: %s" % zone.id)
		for level: CampaignLevelData in zone.levels:
			if level == null or level.id.is_empty():
				errors.append("Level requires an id.")
				continue
			if level_ids.has(level.id):
				errors.append("Duplicate level: %s" % level.id)
			level_ids[level.id] = true
			if level.display_name.is_empty():
				errors.append("Level needs a title: %s" % level.id)
			for content: BaseGameData in level.all_unlocks():
				if content == null or not (content is ItemData or content is SkillData) or content.id.is_empty():
					errors.append("Level unlocks must be items or skills with an id: " + level.id)
					continue
				var key: String = ("item:" if content is ItemData else "skill:") + content.id
				if unlocks.has(key):
					errors.append("Duplicate content unlock: " + key)
				unlocks[key] = true
			errors.append_array(level.validate())
			if level.is_boss and learning_questions(level).is_empty():
				errors.append("Boss requires ordinary levels with learning topics in its zone: " + level.id)
	return errors


func all_levels() -> Array[CampaignLevelData]:
	var result: Array[CampaignLevelData] = []
	for zone: ZoneData in zones:
		result.append_array(zone.levels)
	return result


func learning_questions(level: CampaignLevelData) -> Dictionary[LearningQuestion, LearningTopic]:
	var result: Dictionary[LearningQuestion, LearningTopic] = {}
	if level == null:
		return result
	var topics: Array[LearningTopic] = []
	if not level.is_boss:
		if level.topic != null:
			topics.append(level.topic)
	else:
		for zone: ZoneData in zones:
			if not zone.levels.any(func(candidate: CampaignLevelData) -> bool:
				return candidate != null and candidate.id == level.id):
				continue
			for source: CampaignLevelData in zone.levels:
				if source != null and not source.is_boss and source.topic != null:
					topics.append(source.topic)
			break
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
		player: PlayerData, enemies: Dictionary[String, EnemyData]) -> void:
	var zone_ids: Array[String] = []
	for zone: ZoneData in zones:
		zone_ids.append(zone.id)
	var skill_ids: Array[String] = []
	for skill: SkillData in skills.values():
		if skill.slot != null or skill.ordinary_attack:
			skill_ids.append(skill.id)
	visited_zone_ids = SaveUtils.known_ids(data.get("visited_zone_ids", visited_zone_ids), zone_ids)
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
		if (skill.ordinary_attack or skill.slot != null) \
				and not skill.legacy_only and ProgressionUtils.requirement(skill, self).is_empty() \
				and not owned_skill_ids.has(skill.id):
			owned_skill_ids.append(skill.id)
	var defaults: Dictionary[String, Constants.LevelState] = level_ratings.duplicate()
	var ratings: Dictionary = SaveUtils.dictionary(data.get("level_ratings", defaults))
	level_ratings.clear()
	for level: CampaignLevelData in all_levels():
		level_ratings[level.id] = SaveUtils.safe_int(ratings.get(level.id),
			defaults.get(level.id, Constants.LevelState.UNLOCKED),
			Constants.LevelState.UNLOCKED, Constants.LevelState.GOLD) as Constants.LevelState
	refresh_unlocks(items, skills)
	# Optional in older saves: only newly earned unlocks need a presentation.
	pending_zone_reveal_ids = SaveUtils.known_ids(data.get("pending_zone_reveal_ids", []), zone_ids)
	pending_zone_reveal_ids = pending_zone_reveal_ids.filter(func(zone_id: String) -> bool:
		return zone_ids.find(zone_id) > 0 and is_zone_unlocked(zone_ids.find(zone_id)))
	var saved_level: Variant = data.get("last_level_id", last_level_id)
	var level_ids: Array[String] = []
	for level: CampaignLevelData in all_levels():
		level_ids.append(level.id)
	last_level_id = saved_level if saved_level is String and level_ids.has(saved_level) else ""
	if last_level_id.is_empty() and not zones.is_empty() and not zones[0].levels.is_empty():
		last_level_id = zones[0].levels[0].id


func serialize() -> Dictionary:
	return {"id": id, "visited_zone_ids": visited_zone_ids.duplicate(),
		"pending_zone_reveal_ids": pending_zone_reveal_ids.duplicate(),
		"encountered_enemy_ids": encountered_enemy_ids.duplicate(),
		"unlocked_item_ids": unlocked_item_ids.duplicate(), "owned_item_ids": owned_item_ids.duplicate(),
		"unlocked_skill_ids": unlocked_skill_ids.duplicate(), "owned_skill_ids": owned_skill_ids.duplicate(),
		"level_ratings": level_ratings.duplicate(), "last_level_id": last_level_id}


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
	return CampaignBalance.is_zone_unlocked(index, zones, level_ratings)


func completed_levels(zone: ZoneData) -> int:
	return CampaignBalance.completed_levels(zone, level_ratings)


func incomplete_zone_before(index: int) -> ZoneData:
	return CampaignBalance.incomplete_zone_before(index, zones, level_ratings)


func is_level_unlocked(id_to_find: String) -> bool:
	return level_state(id_to_find) != Constants.LevelState.LOCKED


func level_state(level_id: String) -> Constants.LevelState:
	return CampaignBalance.level_state(level_id, zones, level_ratings)


func is_zone_completed(zone: ZoneData) -> bool:
	if zone == null:
		return false
	for level: CampaignLevelData in zone.levels:
		if level.is_boss and level_ratings.get(level.id, Constants.LevelState.UNLOCKED) >= Constants.LevelState.COMPLETED:
			return true
	return false
