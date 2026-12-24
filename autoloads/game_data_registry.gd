class_name GameDataRegistry extends Node

# --- State ---

var data: RegistryData

# --- Lifecycle ---

func _init(content: RegistryData) -> void:
	assert(content != null, "Load RegistryData before creating the data registry.")
	data = content

# --- Public ---

func item_ids() -> Array[String]:
	return _ids(data.items.keys())


func item_by_id(id: String) -> ItemData:
	return data.items.get(id)


func skill_by_id(id: String) -> SkillData:
	return data.skills.get(id)


func find_skills(predicate: Callable) -> Array[SkillData]:
	var matches: Array[SkillData] = []
	for skill: SkillData in data.skills.values():
		if predicate.call(skill):
			matches.append(skill)
	return matches


func enemy_ids() -> Array[String]:
	return _ids(data.enemies.keys())


func has_enemy(id: String) -> bool:
	return data.enemies.has(id)


func enemy_by_id(id: String) -> EnemyData:
	return data.enemies.get(id)


func zone_ids() -> Array[String]:
	var ids: Array[String] = []
	for zone: ZoneData in data.campaign.zones:
		ids.append(zone.id)
	return ids


func zone_by_id(id: String) -> ZoneData:
	return data.campaign.zone_by_id(id)


func level_by_id(id: String) -> CampaignLevelData:
	return data.levels.get(id)


func course_ids() -> Array[String]:
	return _ids(data.courses.keys())


func has_course(id: String) -> bool:
	return data.courses.has(id)


func course_by_id(id: String) -> LearningCourse:
	return data.courses.get(id)


func topic_by_id(id: String) -> LearningTopic:
	return data.topics.get(id)

# --- Private ---

func _ids(keys: Array) -> Array[String]:
	var ids: Array[String] = []
	ids.assign(keys)
	return ids
