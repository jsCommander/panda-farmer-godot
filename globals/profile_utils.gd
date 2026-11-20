class_name ProfileUtils extends RefCounted

# --- Constants ---

const SAVE_VERSION: int = 7
const LEGACY_LEVEL_IDS: Dictionary[String, String] = {
	"meadow": "forest_nouns", "pastures": "robots_nouns",
	"hearth": "ocean_nouns", "highlands": "space_nouns",
	"numbers_addition": "necropolis_nouns", "numbers_subtraction": "necropolis_adjectives",
	"numbers_multiplication": "necropolis_verbs", "numbers_power": "necropolis_math",
	"numbers_problems": "necropolis_quiz", "numbers_gaps": "necropolis_gaps",
	"numbers_boss": "necropolis_boss",
}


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


static func is_current_save(data: Dictionary) -> bool:
	var version: Variant = data.get("version")
	return (version is int or version is float) and version == SAVE_VERSION \
		and data.get("player") is Dictionary and data.get("campaign") is Dictionary


static func is_supported_save(data: Dictionary) -> bool:
	var version: Variant = data.get("version")
	if not (version is int or version is float) or not is_finite(float(version)):
		return false
	return version == 5 or (version == 6 and data.get("player") is Dictionary and data.get("campaign") is Dictionary) or is_current_save(data)


static func migrate_save(data: Dictionary, player: PlayerData, campaign: CampaignData,
		skills: Dictionary[String, SkillData]) -> Dictionary:
	if data.is_empty() or not is_supported_save(data):
		return {}
	if is_current_save(data):
		return data
	var migrated: Dictionary = migrate_v5_to_v6(data, player, campaign, skills) if data.get("version") == 5 else data.duplicate(true)
	return _migrate_v6_to_v7(migrated, player)


static func migrate_v5_to_v6(data: Dictionary, player: PlayerData, campaign: CampaignData,
		skills: Dictionary[String, SkillData]) -> Dictionary:
	if data.get("version") != 5:
		return {}
	var equipment: Array[Dictionary] = []
	var equipped: Dictionary = dictionary(data.get("equipped_cosmetics"))
	var assigned_kinds: Dictionary[int, bool] = {}
	for slot: EquipmentSlotData in player.equipment_slots:
		if equipped.has(str(slot.kind)) and not assigned_kinds.has(slot.kind):
			equipment.append({"slot_id": slot.id, "item_id": equipped[str(slot.kind)]})
			assigned_kinds[slot.kind] = true
	var owned: Array[String] = known_ids(data.get("owned_skills", campaign.owned_skill_ids), skills.keys())
	var assignments: Array[Dictionary] = _v5_skill_assignments(data.get("skill_slots"), player)
	var encountered: Array[String] = []
	if not data.has("encountered_enemies"):
		encountered = campaign.encountered_enemy_ids.duplicate()
	for enemy_id: Variant in dictionary(data.get("encountered_enemies")):
		if enemy_id is String:
			encountered.append(enemy_id)
	var last_level: String = _v5_last_level(data, campaign)
	var ratings: Dictionary = _level_ratings(dictionary(data.get("stars", campaign.level_ratings)))
	var visited: Array[String] = campaign.visited_zone_ids.duplicate()
	for zone: ZoneData in campaign.zones:
		for level: CampaignLevelData in zone.levels:
			if (safe_int(ratings.get(level.id), 0, 0, 3) > 0 or level.id == last_level) and not visited.has(zone.id):
				visited.append(zone.id)
	var migrated_campaign: Dictionary = campaign.serialize()
	migrated_campaign.visited_zone_ids = visited
	migrated_campaign.encountered_enemy_ids = encountered
	migrated_campaign.owned_item_ids = data.get("owned_cosmetics", campaign.owned_item_ids)
	migrated_campaign.owned_skill_ids = owned
	migrated_campaign.level_ratings = ratings
	migrated_campaign.last_level_id = last_level
	for slot: SkillSlotData in player.skill_slots:
		if slot.trigger == Constants.SkillTrigger.CORRECT_ANSWER:
			assignments.append({"slot_id": slot.id, "skill_id": data.get("ordinary_attack",
				slot.skill.id if slot.skill != null else "")})
	return {"version": 6,
		"player": {"money": data.get("coins", player.money), "equipment_slots": equipment, "skill_slots": assignments,
		},
		"campaign": migrated_campaign}


static func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parser: JSON = JSON.new()
	var error: Error = parser.parse(file.get_as_text())
	var result: Variant = parser.data
	if error != OK or not result is Dictionary:
		Log.log_warn("SaveData", "Invalid save file: %s" % path)
		return {}
	if not is_supported_save(result):
		Log.log_warn("SaveData", "Unsupported save version or invalid sections: %s" % path)
		return {}
	return result

# --- Private ---

static func _migrate_v6_to_v7(data: Dictionary, player: PlayerData) -> Dictionary:
	var saved_player: Dictionary = dictionary(data.get("player"))
	var assignments: Dictionary[String, String] = slot_assignments(saved_player.get("skill_slots"), "skill_id")
	for slot: SkillSlotData in player.skill_slots:
		if slot.trigger == Constants.SkillTrigger.CORRECT_ANSWER and not assignments.has(slot.id):
			var legacy: Variant = saved_player.get("basic_attack_id", slot.skill.id if slot.skill != null else "")
			if legacy is String:
				assignments[slot.id] = legacy
	var slots: Array[Dictionary] = []
	for id: String in assignments:
		slots.append({"slot_id": id, "skill_id": assignments[id]})
	saved_player.skill_slots = slots
	saved_player.erase("basic_attack_id")
	var saved_campaign: Dictionary = dictionary(data.get("campaign"))
	saved_campaign.level_ratings = _level_ratings(dictionary(saved_campaign.get("level_ratings")))
	var last: Variant = saved_campaign.get("last_level_id", "")
	saved_campaign.last_level_id = LEGACY_LEVEL_IDS.get(last, last) if last is String else ""
	for field: String in ["visited_zone_ids", "encountered_enemy_ids"]:
		var values: Variant = saved_campaign.get(field, [])
		if values is Array:
			for index: int in values.size():
				if values[index] == "numbers":
					values[index] = "necropolis"
				elif values[index] == "numbers_boss":
					values[index] = "necropolis_boss"
	data.version = SAVE_VERSION
	data.player = saved_player
	data.campaign = saved_campaign
	return data


static func _level_ratings(value: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for id: Variant in value:
		if id is String:
			var current: String = LEGACY_LEVEL_IDS.get(id, id)
			result[current] = maxi(safe_int(result.get(current), 0, 0, 3), safe_int(value[id], 0, 0, 3))
	return result

static func _v5_skill_assignments(value: Variant, player: PlayerData) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not value is Array:
		return result
	var assigned_kinds: Dictionary[int, bool] = {}
	for slot: SkillSlotData in player.skill_slots:
		if slot.trigger == Constants.SkillTrigger.CORRECT_ANSWER:
			continue
		if assigned_kinds.has(slot.kind):
			continue
		if slot.kind >= 0 and slot.kind < value.size():
			# V5 stored fixed kind indices; V6 stores concrete slot IDs.
			result.append({"slot_id": slot.id, "skill_id": value[slot.kind]})
		assigned_kinds[slot.kind] = true
	return result


static func _v5_last_level(data: Dictionary, campaign: CampaignData) -> String:
	if not data.has("last_level") and not data.has("last_zone"):
		return campaign.last_level_id
	var saved: Variant = data.get("last_level", "")
	if not saved is String or saved.is_empty():
		saved = data.get("last_zone", "")
	if not saved is String:
		return ""
	saved = LEGACY_LEVEL_IDS.get(saved, saved)
	if saved == "numbers":
		saved = "necropolis"
	for level: CampaignLevelData in campaign.all_levels():
		if level.id == saved:
			return saved
	for zone: ZoneData in campaign.zones:
		if zone.id == saved and not zone.levels.is_empty():
			return zone.levels[0].id
	return ""
