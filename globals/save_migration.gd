class_name SaveMigration extends RefCounted

# --- Constants ---

const SAVE_VERSION: int = 10
const LEGACY_LEVEL_IDS: Dictionary[String, String] = {
	"meadow": "forest_nouns", "pastures": "robots_nouns",
	"hearth": "ocean_nouns", "highlands": "space_nouns",
	"numbers_addition": "necropolis_nouns", "numbers_subtraction": "necropolis_adjectives",
	"numbers_multiplication": "necropolis_verbs", "numbers_power": "necropolis_math",
	"numbers_problems": "necropolis_quiz", "numbers_gaps": "necropolis_gaps",
	"numbers_boss": "necropolis_boss",
}


# --- Public ---

static func is_current_save(data: Dictionary) -> bool:
	var version: Variant = data.get("version")
	return (version is int or version is float) and version == SAVE_VERSION \
		and data.get("player") is Dictionary and data.get("campaign") is Dictionary


static func is_supported_save(data: Dictionary) -> bool:
	var version: Variant = data.get("version")
	if not (version is int or version is float) or not is_finite(float(version)):
		return false
	return version == 5 or is_current_save(data) or ((version == 6 or version == 7 or version == 8 or version == 9)
		and data.get("player") is Dictionary and data.get("campaign") is Dictionary)


static func migrate_save(data: Dictionary, player: PlayerData, campaign: CampaignData,
		skills: Dictionary[String, SkillData], items: Dictionary[String, ItemData],
		enemies: Dictionary[String, EnemyData]) -> Dictionary:
	if data.is_empty() or not is_supported_save(data):
		return {}
	if is_current_save(data):
		return _remove_missing_content(data, player, skills, items, enemies)
	var migrated: Dictionary = migrate_v5_to_v6(data, player, campaign, skills) if data.get("version") == 5 else data.duplicate(true)
	if migrated.get("version") == 6:
		migrated = migrate_v6_to_v7(migrated, player)
	if migrated.get("version") == 7:
		migrated = migrate_v7_to_v8(migrated)
	if migrated.get("version") == 8:
		migrated = migrate_v8_to_v9(migrated, player, skills)
	return migrate_v9_to_v10(migrated, player, skills, items, enemies)


static func migrate_v5_to_v6(data: Dictionary, player: PlayerData, campaign: CampaignData,
		skills: Dictionary[String, SkillData]) -> Dictionary:
	if data.get("version") != 5:
		return {}
	var equipment: Array[Dictionary] = []
	var equipped: Dictionary = SaveUtils.dictionary(data.get("equipped_cosmetics"))
	var assigned_kinds: Dictionary[int, bool] = {}
	for slot: EquipmentSlotData in player.equipment_slots:
		if equipped.has(str(slot.kind)) and not assigned_kinds.has(slot.kind):
			equipment.append({"slot_id": slot.id, "item_id": equipped[str(slot.kind)]})
			assigned_kinds[slot.kind] = true
	var valid_ids: Array = skills.keys()
	valid_ids.append_array(SkillIds.LEGACY.keys())
	var owned: Array[String] = SaveUtils.known_ids(data.get("owned_skills", campaign.owned_skill_ids), valid_ids)
	var assignments: Array[Dictionary] = _v5_skill_assignments(data.get("skill_slots"), player)
	var encountered: Array[String] = []
	if not data.has("encountered_enemies"):
		encountered = campaign.encountered_enemy_ids.duplicate()
	for enemy_id: Variant in SaveUtils.dictionary(data.get("encountered_enemies")):
		if enemy_id is String:
			encountered.append(enemy_id)
	var last_level: String = _v5_last_level(data, campaign)
	var ratings: Dictionary = _level_ratings(SaveUtils.dictionary(data.get("stars", campaign.level_ratings)))
	var visited: Array[String] = campaign.visited_zone_ids.duplicate()
	for zone: ZoneData in campaign.zones:
		for level: CampaignLevelData in zone.levels:
			if (SaveUtils.safe_int(ratings.get(level.id), 0, 0, 3) > 0 or level.id == last_level) and not visited.has(zone.id):
				visited.append(zone.id)
	var migrated_campaign: Dictionary = campaign.serialize()
	migrated_campaign.visited_zone_ids = visited
	migrated_campaign.encountered_enemy_ids = encountered
	migrated_campaign.owned_item_ids = data.get("owned_cosmetics", campaign.owned_item_ids)
	migrated_campaign.owned_skill_ids = owned
	migrated_campaign.level_ratings = ratings
	migrated_campaign.last_level_id = last_level
	var basic_attack: Variant = ""
	for slot: SkillSlotData in player.skill_slots:
		if slot.trigger == Constants.SkillTrigger.CORRECT_ANSWER:
			basic_attack = data.get("ordinary_attack", slot.skill.id if slot.skill != null else "")
	return {"version": 6,
		"player": {"money": data.get("coins", player.money), "equipment_slots": equipment,
			"skill_slots": assignments, "basic_attack_id": basic_attack,
		},
		"campaign": migrated_campaign}.duplicate(true)


static func migrate_v6_to_v7(source: Dictionary, player: PlayerData) -> Dictionary:
	if source.get("version") != 6:
		return {}
	var data: Dictionary = source.duplicate(true)
	var saved_player: Dictionary = SaveUtils.dictionary(data.get("player"))
	var assignments: Dictionary[String, String] = SaveUtils.slot_assignments(saved_player.get("skill_slots"), "skill_id")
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
	var saved_campaign: Dictionary = SaveUtils.dictionary(data.get("campaign"))
	saved_campaign.level_ratings = _level_ratings(SaveUtils.dictionary(saved_campaign.get("level_ratings")))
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
	data.version = 7
	data.player = saved_player
	data.campaign = saved_campaign
	return data


static func migrate_v7_to_v8(source: Dictionary) -> Dictionary:
	if source.get("version") != 7:
		return {}
	var data: Dictionary = source.duplicate(true)
	var saved_player: Dictionary = SaveUtils.dictionary(data.get("player"))
	saved_player.question_progress = SaveUtils.dictionary(saved_player.get("question_progress"))
	saved_player.topic_last_practiced_at = SaveUtils.dictionary(saved_player.get("topic_last_practiced_at"))
	data.player = saved_player
	data.version = 8
	return data


static func migrate_v8_to_v9(source: Dictionary, player: PlayerData, skills: Dictionary[String, SkillData]) -> Dictionary:
	if source.get("version") != 8:
		return {}
	var data: Dictionary = source.duplicate(true)
	var saved_player: Dictionary = SaveUtils.dictionary(data.get("player"))
	var saved_campaign: Dictionary = SaveUtils.dictionary(data.get("campaign"))
	for field: String in ["owned_skill_ids", "unlocked_skill_ids"]:
		var values: Variant = saved_campaign.get(field)
		if values is Array:
			var mapped: Array[String] = []
			for value: Variant in values:
				if value is String:
					var id: String = SkillIds.LEGACY.get(value, value)
					if not mapped.has(id):
						mapped.append(id)
			saved_campaign[field] = mapped
	var assignments: Dictionary[String, String] = SaveUtils.slot_assignments(saved_player.get("skill_slots"), "skill_id")
	var restored: Dictionary[String, String] = {}
	var moved: Array[SkillData] = []
	for slot_id: String in assignments:
		var id: String = SkillIds.LEGACY.get(assignments[slot_id], assignments[slot_id])
		var slot: SkillSlotData = player.skill_slot(slot_id)
		var skill: SkillData = skills.get(id)
		if slot != null and (id.is_empty() or skill == null or slot.accepts(skill)):
			restored[slot_id] = id if skill != null else ""
		elif skill != null:
			moved.append(skill)
	for skill: SkillData in moved:
		for slot: SkillSlotData in player.skill_slots:
			if not restored.has(slot.id) and slot.accepts(skill):
				restored[slot.id] = skill.id
				break
	var slots: Array[Dictionary] = []
	for slot_id: String in restored:
		slots.append({"slot_id": slot_id, "skill_id": restored[slot_id]})
	# Older saves stored the free ordinary attack as an assignment without ownership.
	# Keep that selection even when the same card now opens through a zone reward.
	var owned: Array[String] = SaveUtils.known_ids(saved_campaign.get("owned_skill_ids", []), skills.keys())
	for id: String in restored.values():
		var skill: SkillData = skills.get(id)
		if skill != null and skill.ordinary_attack and skill.price == 0 and not owned.has(id):
			owned.append(id)
	saved_campaign.owned_skill_ids = owned
	saved_player.skill_slots = slots
	data.player = saved_player
	data.campaign = saved_campaign
	data.version = 9
	return data


static func migrate_v9_to_v10(source: Dictionary, player: PlayerData,
		skills: Dictionary[String, SkillData], items: Dictionary[String, ItemData],
		enemies: Dictionary[String, EnemyData]) -> Dictionary:
	if source.get("version") != 9:
		return {}
	var data: Dictionary = _remove_missing_content(source, player, skills, items, enemies)
	data.version = SAVE_VERSION
	return data

# --- Private ---

static func _remove_missing_content(source: Dictionary, player: PlayerData,
		skills: Dictionary[String, SkillData], items: Dictionary[String, ItemData],
		enemies: Dictionary[String, EnemyData]) -> Dictionary:
	var data: Dictionary = source.duplicate(true)
	var saved_player: Dictionary = SaveUtils.dictionary(data.get("player"))
	var saved_campaign: Dictionary = SaveUtils.dictionary(data.get("campaign"))
	var skill_ids: Array[String] = []
	for skill: SkillData in skills.values():
		if skill.ordinary_attack or skill.slot != null:
			skill_ids.append(skill.id)
	for field: String in ["owned_item_ids", "unlocked_item_ids"]:
		if saved_campaign.has(field):
			saved_campaign[field] = SaveUtils.known_ids(saved_campaign[field], items.keys())
	for field: String in ["owned_skill_ids", "unlocked_skill_ids"]:
		if saved_campaign.has(field):
			saved_campaign[field] = SaveUtils.known_ids(saved_campaign[field], skill_ids)
	if saved_campaign.has("encountered_enemy_ids"):
		saved_campaign.encountered_enemy_ids = SaveUtils.known_ids(saved_campaign.encountered_enemy_ids, enemies.keys())
	if saved_player.has("equipment_slots"):
		var assignments: Dictionary[String, String] = SaveUtils.slot_assignments(saved_player.equipment_slots, "item_id")
		var slots: Array[Dictionary] = []
		for slot_id: String in assignments:
			if player.equipment_slot(slot_id) != null:
				var id: String = assignments[slot_id]
				slots.append({"slot_id": slot_id, "item_id": id if items.has(id) else ""})
		saved_player.equipment_slots = slots
	if saved_player.has("skill_slots"):
		var assignments: Dictionary[String, String] = SaveUtils.slot_assignments(saved_player.skill_slots, "skill_id")
		var slots: Array[Dictionary] = []
		for slot_id: String in assignments:
			if player.skill_slot(slot_id) != null:
				var id: String = assignments[slot_id]
				slots.append({"slot_id": slot_id, "skill_id": id if skill_ids.has(id) else ""})
		saved_player.skill_slots = slots
	data.player = saved_player
	data.campaign = saved_campaign
	return data


static func _level_ratings(value: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for id: Variant in value:
		if id is String:
			var current: String = LEGACY_LEVEL_IDS.get(id, id)
			result[current] = maxi(SaveUtils.safe_int(result.get(current), 0, 0, 3), SaveUtils.safe_int(value[id], 0, 0, 3))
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
