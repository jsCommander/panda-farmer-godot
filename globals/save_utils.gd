class_name SaveUtils extends RefCounted

# --- Constants ---

const MAX_FILE_BYTES: int = 4 * 1024 * 1024

# --- Public ---

static func safe_int(value: Variant, fallback: int, minimum: int, maximum: int) -> int:
	if value is int:
		return clampi(value, minimum, maximum)
	if value is float and is_finite(value):
		return int(clampf(value, minimum, maximum))
	return fallback


## valid_ids может быть списком ID или словарём, индексированным по ID.
static func known_ids(value: Variant, valid_ids: Variant) -> Array[String]:
	var result: Array[String] = []
	if value is Array:
		for id: Variant in value:
			if id is String and valid_ids.has(id) and not result.has(id):
				result.append(id)
	return result


static func known_skill_ids(value: Variant, skills: Dictionary) -> Array[String]:
	return known_ids(value, skills).filter(func(id: String) -> bool: return has_player_skill(skills, id))


static func has_player_skill(skills: Dictionary, id: String) -> bool:
	var entry: Variant = skills.get(id)
	if entry is String:
		return true # Индекс путей включает только навыки игрока.
	return entry is SkillData and entry.is_equippable()


static func slot_assignments(value: Variant, key: String) -> Dictionary[String, String]:
	var result: Dictionary[String, String] = {}
	if value is Array:
		for entry: Variant in value:
			if entry is Dictionary and entry.get("slot_id") is String and entry.get(key) is String:
				result[entry.slot_id] = entry[key]
	return result


static func dictionary(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func export_json(data: Dictionary) -> String:
	return JSON.stringify(data, "\t", true, true) + "\n"


static func backup_summary(player: Dictionary, campaign: Dictionary) -> String:
	var ratings: Dictionary = campaign.level_ratings.duplicate()
	var library: Dictionary = dictionary(campaign.get("time_library"))
	ratings.merge(dictionary(library.get("level_ratings")))
	var completed: int = 0
	for rating: int in ratings.values():
		if rating >= Constants.LevelState.COMPLETED:
			completed += 1
	return "%s, %s, открыто: %s, %s" % [
		_ru_count(completed, "уровень", "уровня", "уровней"),
		_ru_count(int(player.money), "монета", "монеты", "монет"),
		_ru_count(campaign.unlocked_skill_ids.size(), "навык", "навыка", "навыков"),
		_ru_count(campaign.unlocked_item_ids.size(), "вещь", "вещи", "вещей"),
	]


static func parse_json(text: String) -> Dictionary:
	var result: Dictionary = {"data": {}, "error": "", "source_version": 0}
	if text.to_utf8_buffer().size() > MAX_FILE_BYTES:
		result.error = "Файл слишком большой. Максимум — 4 МБ."
		return result
	var parser: JSON = JSON.new()
	if parser.parse(text) != OK:
		result.error = "Файл повреждён или не является сохранением игры."
	elif not parser.data is Dictionary:
		result.error = "Файл повреждён или не является сохранением игры."
	else:
		result.data = parser.data
	return result


static func prepare_import(data: Dictionary, player_template: PlayerData, campaign_template: CampaignData,
		items: Dictionary, skills: Dictionary, enemy_ids: Array[String], courses: Dictionary = {}) -> Dictionary:
	var result: Dictionary = {"data": {}, "error": "", "source_version": 0}
	if not SaveMigration.is_supported_save(data):
		result.error = "Это сохранение не поддерживается. Проверьте файл или обновите игру."
		return result
	result.source_version = int(data.version)
	if not _valid_structure(data):
		result.error = "Сохранение повреждено. Выберите другую копию файла."
		return result
	var profiles: Dictionary = data.language_profiles if data.version >= SaveMigration.LANGUAGE_PROFILES_VERSION else {}
	for id: String in profiles:
		var profile: Dictionary = profiles[id]
		profile = {"version": SaveMigration.SAVE_VERSION, "player": profile.player, "campaign": profile.campaign}
		if not _valid_structure(profile):
			result.error = "Повреждены данные языковых прохождений."
			return result
	var migrated: Dictionary = SaveMigration.migrate_save(data, player_template, campaign_template, skills, items, enemy_ids)
	var language_id: String = migrated.learning_language
	var language_ids: Array[String] = []
	language_ids.assign(migrated.language_profiles.keys())
	language_ids.append(language_id)
	for id: String in language_ids:
		if not courses.has(id) and id != Constants.DEFAULT_LEARNING_LANGUAGE:
			result.error = "В сохранении есть язык, который не поддерживается этой версией игры."
			return result
	var course: LearningCourse = courses.get(language_id) as LearningCourse
	var active: Dictionary = _normalize_profile(migrated, player_template, campaign_template, items, skills, enemy_ids, course)
	if not active.error.is_empty():
		result.error = active.error
		return result
	var normalized: Dictionary = {}
	for id: String in migrated.language_profiles:
		course = courses.get(id) as LearningCourse
		var profile: Dictionary = _normalize_profile(migrated.language_profiles[id], player_template, campaign_template,
			items, skills, enemy_ids, course)
		if not profile.error.is_empty():
			result.error = profile.error
			return result
		normalized[id] = profile.data
	result.data = {"version": SaveMigration.SAVE_VERSION, "learning_language": language_id,
		"player": active.data.player, "campaign": active.data.campaign, "language_profiles": normalized}
	return result


# --- Private ---

static func _ru_count(value: int, one: String, few: String, many: String) -> String:
	var last_digit: int = value % 10
	var last_two_digits: int = value % 100
	var noun: String = many
	if last_two_digits < 11 or last_two_digits > 14:
		if last_digit == 1:
			noun = one
		elif last_digit >= 2 and last_digit <= 4:
			noun = few
	return "%d %s" % [value, noun]


static func _normalize_profile(data: Dictionary, player_template: PlayerData, campaign_template: CampaignData,
		items: Dictionary, skills: Dictionary, enemy_ids: Array[String], course: LearningCourse) -> Dictionary:
	var player: PlayerData = player_template.create_state()
	var campaign: CampaignData = campaign_template.create_state()
	if course != null:
		campaign.learning_course = course
	if data.campaign.get("id", campaign.id) != campaign.id:
		return {"data": {}, "error": "Это сохранение другой кампании."}
	campaign.restore(data.campaign, items, skills, player, enemy_ids, dictionary(data.player.get("time_library")))
	player.restore(data.player, campaign, items, skills)
	return {"data": {"player": player.serialize(), "campaign": campaign.serialize()}, "error": ""}


static func _valid_structure(data: Dictionary) -> bool:
	var player: Dictionary = data.player
	var campaign: Dictionary = data.campaign
	if player.has("unlocks"):
		var unlocks: Dictionary = dictionary(player.unlocks)
		if not _whole_number(unlocks.get("ship_level"), CampaignData.MAX_SHIP_LEVEL) \
				or not _string_array(unlocks.get("characters")) or not _string_array(unlocks.get("recipes")):
			return false
	for flag: String in ["first_landing", "merchant_rescued", "smith_rescued", "trainer_rescued"]:
		if campaign.has(flag) and campaign[flag] is not bool:
			return false
	if campaign.has("ship_level") and not _whole_number(campaign.ship_level, CampaignData.MAX_SHIP_LEVEL):
		return false
	if not _whole_number(player.get("money"), Constants.MAX_MONEY) \
			or not _slots(player.get("equipment_slots"), "item_id") or not _slots(player.get("skill_slots"), "skill_id"):
		return false
	if not _optional_strings(campaign, ["last_level_id"]):
		return false
	for field: String in ["ore", "essence"]:
		if campaign.has(field) and not _whole_number(campaign[field], Constants.MAX_PROGRESSION_COUNTER):
			return false
	if campaign.has("recipes") and not _string_array(campaign.recipes):
		return false
	if campaign.has("announced_recipes") and not _string_array(campaign.announced_recipes):
		return false
	for counters: Variant in [campaign.get("stock", {}), player.get("forge_ranks", {})]:
		if not counters is Dictionary:
			return false
		for amount: Variant in counters.values():
			if not _whole_number(amount, Constants.MAX_PROGRESSION_COUNTER):
				return false
	if not campaign.get("id") is String or not _ratings(campaign.get("level_ratings"), 3 if data.version == 10 else Constants.LevelState.GOLD):
		return false
	for field: String in ["owned_item_ids", "owned_skill_ids", "visited_zone_ids", "encountered_enemy_ids", "unlocked_item_ids", "unlocked_skill_ids"]:
		if not _string_array(campaign.get(field)):
			return false
	for field: String in ["question_progress", "topic_last_practiced_at"]:
		if player.has(field) and not player[field] is Dictionary:
			return false
	if campaign.has("pending_zone_reveal_ids") and not _string_array(campaign.pending_zone_reveal_ids):
		return false
	return true


static func _whole_number(value: Variant, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and value >= 0 and value <= maximum and float(value) == floorf(float(value))


static func _string_array(value: Variant) -> bool:
	if not value is Array:
		return false
	for entry: Variant in value:
		if not entry is String:
			return false
	return true


static func _ratings(value: Variant, maximum: int) -> bool:
	if not value is Dictionary:
		return false
	for key: Variant in value:
		if not key is String or not _whole_number(value[key], maximum):
			return false
	return true


static func _slots(value: Variant, key: String) -> bool:
	if not value is Array:
		return false
	var ids: Dictionary[String, bool] = {}
	for entry: Variant in value:
		if not entry is Dictionary or not entry.get("slot_id") is String or not entry.get(key) is String:
			return false
		if entry.slot_id.is_empty() or ids.has(entry.slot_id):
			return false
		ids[entry.slot_id] = true
	return true


static func _optional_strings(data: Dictionary, fields: Array[String]) -> bool:
	for field: String in fields:
		if data.has(field) and not data[field] is String:
			return false
	return true
