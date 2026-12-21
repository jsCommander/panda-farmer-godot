class_name GameDataRegistry extends Node

# --- Constants ---

const CATALOG_PATH: String = "res://game_data/catalog/main_catalog.tres"
const CAMPAIGN_PATH: String = "res://game_data/campaign/main_campaign.tres"

# --- State ---

var initialized: bool = false
var _catalog: GameContentCatalog

# --- Public ---

func initialize() -> void:
	if initialized:
		return
	_catalog = load(CATALOG_PATH) as GameContentCatalog
	assert(_catalog != null, "The game needs its content path index.")
	initialized = true


func campaign_template() -> CampaignData:
	return load(CAMPAIGN_PATH) as CampaignData


func item_ids() -> Array[String]:
	return _ids(_catalog.items.keys())


func item_paths() -> Dictionary[String, String]:
	return _catalog.items


func item_by_id(id: String) -> ItemData:
	return GameContentCatalog.resolve(_catalog.items, id) as ItemData


func skill_paths() -> Dictionary[String, String]:
	return _catalog.skills


func skill_by_id(id: String) -> SkillData:
	return GameContentCatalog.resolve(_catalog.skills, id) as SkillData


func find_skills(predicate: Callable) -> Array[SkillData]:
	var matches: Array[SkillData] = []
	for id: String in _catalog.skills:
		var skill: SkillData = skill_by_id(id)
		if predicate.call(skill):
			matches.append(skill)
	return matches


func enemy_ids() -> Array[String]:
	return _ids(_catalog.enemies.keys())


func enemy_entries() -> Dictionary[String, EnemyCatalogEntry]:
	return _catalog.enemies


func has_enemy(id: String) -> bool:
	return _catalog.enemies.has(id)


func enemy_by_id(id: String) -> EnemyData:
	var entry: EnemyCatalogEntry = _catalog.enemies.get(id)
	if entry == null:
		return null
	var enemy: EnemyData = load(entry.data_path) as EnemyData
	assert(enemy != null, "Catalog entry '%s' needs EnemyData at '%s'." % [id, entry.data_path])
	return enemy


func zone_ids() -> Array[String]:
	return _ids(_catalog.zones.keys())


func zone_by_id(id: String) -> ZoneData:
	return GameContentCatalog.resolve(_catalog.zones, id) as ZoneData


func level_paths() -> Dictionary[String, String]:
	return _catalog.levels


func level_by_id(id: String) -> CampaignLevelData:
	return GameContentCatalog.resolve(_catalog.levels, id) as CampaignLevelData


func course_ids() -> Array[String]:
	return _ids(_catalog.courses.keys())


func course_paths() -> Dictionary[String, String]:
	return _catalog.courses


func has_course(id: String) -> bool:
	return _catalog.courses.has(id)


func course_by_id(id: String) -> LearningCourse:
	return GameContentCatalog.resolve(_catalog.courses, id) as LearningCourse


func topic_by_id(id: String) -> LearningTopic:
	return GameContentCatalog.resolve(_catalog.topics, id) as LearningTopic

# --- Private ---

func _ids(keys: Array) -> Array[String]:
	var ids: Array[String] = []
	ids.assign(keys)
	return ids
