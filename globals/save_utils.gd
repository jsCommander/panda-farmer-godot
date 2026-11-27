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


static func known_ids(value: Variant, valid_ids: Array) -> Array[String]:
	var result: Array[String] = []
	if value is Array:
		for id: Variant in value:
			if id is String and valid_ids.has(id) and not result.has(id):
				result.append(id)
	return result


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


static func parse_json(text: String) -> Dictionary:
	var result: Dictionary = {"data": {}, "error": "", "source_version": 0}
	if text.to_utf8_buffer().size() > MAX_FILE_BYTES:
		result.error = "Файл слишком большой. Максимум — 4 МБ."
		return result
	var parser: JSON = JSON.new()
	if parser.parse(text) != OK:
		result.error = "Некорректный JSON: строка %d." % parser.get_error_line()
	elif not parser.data is Dictionary:
		result.error = "Сохранение должно быть JSON-объектом."
	else:
		result.data = parser.data
	return result


static func prepare_import(data: Dictionary, player_template: PlayerData, campaign_template: CampaignData,
		items: Dictionary[String, ItemData], skills: Dictionary[String, SkillData],
		enemies: Dictionary[String, EnemyData]) -> Dictionary:
	var result: Dictionary = {"data": {}, "error": "", "source_version": 0}
	if not SaveMigration.is_supported_save(data):
		result.error = "Неизвестная версия или неверная структура сохранения. Поддерживаются V5–V%d." % SaveMigration.SAVE_VERSION
		return result
	result.source_version = int(data.version)
	if not _valid_structure(data):
		result.error = "Сохранение повреждено: проверьте монеты, покупки, слоты и результаты уровней."
		return result
	var player: PlayerData = player_template.create_state()
	var campaign: CampaignData = campaign_template.create_state()
	var migrated: Dictionary = SaveMigration.migrate_save(data, player, campaign, skills, items, enemies)
	if migrated.campaign.get("id", campaign.id) != campaign.id:
		result.error = "Это сохранение другой кампании."
		return result
	campaign.restore(migrated.campaign, items, skills, player, enemies)
	player.restore(migrated.player, campaign, items, skills)
	result.data = {"version": SaveMigration.SAVE_VERSION, "player": player.serialize(), "campaign": campaign.serialize()}
	return result


static func import_summary(data: Dictionary, source_version: int) -> String:
	var completed: int = 0
	for rating: Variant in data.campaign.level_ratings.values():
		if rating > 0:
			completed += 1
	var version: String = "Формат V%d — миграция не нужна." % source_version
	if source_version != SaveMigration.SAVE_VERSION:
		version = "Формат V%d → V%d — будет выполнена миграция." % [source_version, SaveMigration.SAVE_VERSION]
	return "%s\nМонеты: %d · Пройдено уровней: %d\nВ коллекции — вещей: %d · Навыков: %d\n\nИмпорт заменит текущий прогресс. Рекомендуем сначала экспортировать его." % [
		version, data.player.money, completed, data.campaign.owned_item_ids.size(), data.campaign.owned_skill_ids.size()]

# --- Private ---

static func _valid_structure(data: Dictionary) -> bool:
	if data.version == 5:
		return _whole_number(data.get("coins"), Constants.MAX_MONEY) \
			and _string_array(data.get("owned_cosmetics")) and _string_array(data.get("owned_skills")) \
			and _string_array(data.get("skill_slots")) and _string_values(data.get("equipped_cosmetics")) \
			and _ratings(data.get("stars")) \
			and _optional_strings(data, ["ordinary_attack", "last_level", "last_zone"]) \
			and (not data.has("encountered_enemies") or data.encountered_enemies is Dictionary)
	var player: Dictionary = data.player
	var campaign: Dictionary = data.campaign
	if not _whole_number(player.get("money"), Constants.MAX_MONEY) \
			or not _slots(player.get("equipment_slots"), "item_id") or not _slots(player.get("skill_slots"), "skill_id"):
		return false
	if not _optional_strings(player, ["basic_attack_id"]) or not _optional_strings(campaign, ["last_level_id"]):
		return false
	if not campaign.get("id") is String or not _ratings(campaign.get("level_ratings")):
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


static func _string_values(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for key: Variant in value:
		if not key is String or not value[key] is String:
			return false
	return true


static func _ratings(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for key: Variant in value:
		if not key is String or not _whole_number(value[key], 3):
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
