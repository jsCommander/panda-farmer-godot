class_name CampaignProfile extends RefCounted

# --- State ---

# Persistent player state, deliberately separate from immutable content Resources.
var coins: int = 0
## Best rating per level (0–3), not an accumulated or spendable currency.
var stars: Dictionary[String, int] = {}
var owned_cosmetics: Array[String] = []
var equipped_cosmetics: Dictionary[int, String] = {}
var skill_slots: Array[String] = []
var owned_skills: Array[String] = []
var last_zone: String = ""
var last_level: String = ""
var encountered_enemies: Dictionary[String, int] = {}
var ordinary_attack: String = "basic_attack"


# --- Public ---

func restore(data: Dictionary, campaign: CampaignData,
		all_skills: Dictionary[String, SkillData], cosmetics: Dictionary[String, CosmeticData],
		player: PlayerData = preload("res://game_data/player/default_player.tres")) -> void:
	coins = ProfileUtils.safe_int(data.get("coins"), player.starting_coins, 0, 2_000_000_000)
	encountered_enemies.clear()
	var encountered: Variant = data.get("encountered_enemies", {})
	if encountered is Dictionary:
		for enemy_id: Variant in encountered:
			if enemy_id is String and enemy_id.length() <= 100:
				# Keep the V4 dictionary format; old level values now mean discovery only.
				encountered_enemies[enemy_id] = 1
	stars.clear()
	var saved_stars: Variant = data.get("stars", {})
	if saved_stars is Dictionary:
		for level: CampaignLevelData in campaign.all_levels():
			stars[level.id] = ProfileUtils.safe_int(saved_stars.get(level.id), 0, 0, 3)
	owned_cosmetics.clear()
	var owned: Variant = data.get("owned_cosmetics", [])
	if owned is Array:
		for id: Variant in owned:
			if id is String and cosmetics.has(id) and not owned_cosmetics.has(id):
				owned_cosmetics.append(id)
	equipped_cosmetics.clear()
	var equipped: Variant = data.get("equipped_cosmetics", {})
	if equipped is Dictionary:
		for slot: int in Constants.CosmeticSlot.values():
			var id: Variant = equipped.get(str(slot), "")
			if id is String and owned_cosmetics.has(id) and cosmetics[id].slot == slot:
				equipped_cosmetics[slot] = id
	owned_skills.clear()
	for skill: SkillData in player.default_skills:
		owned_skills.append(skill.id)
	var purchased: Variant = data.get("owned_skills", [])
	if ProfileUtils.safe_int(data.get("version"), 1, 1, 100) >= 2 and purchased is Array:
		for id: Variant in purchased:
			if id is String and all_skills.has(id) and all_skills[id].slot != null and not owned_skills.has(id):
				owned_skills.append(id)
	skill_slots.clear()
	var saved_skills: Variant = data.get("skill_slots", [])
	# V1 had three freely equipped combo skills. Preserve those choices, not the whole catalog.
	var legacy_slots: Dictionary[int, String] = {}
	if data.get("version", 1) == 1 and saved_skills is Array:
		for id: Variant in saved_skills.slice(0, 3):
			if id is String and all_skills.has(id) and all_skills[id].slot != null:
				legacy_slots[all_skills[id].slot.kind] = id
				if not owned_skills.has(id):
					owned_skills.append(id)
	for slot: int in player.default_skills.size():
		var id: String = player.default_skills[slot].id
		if legacy_slots.has(slot):
			id = legacy_slots[slot]
		elif saved_skills is Array and slot < saved_skills.size():
			var saved_id: Variant = saved_skills[slot]
			if saved_id is String and owned_skills.has(saved_id) and all_skills[saved_id].slot.kind == slot:
				id = saved_id
		skill_slots.append(id)
	ordinary_attack = "basic_attack"
	var saved_attack: Variant = data.get("ordinary_attack", "basic_attack")
	if saved_attack is String and all_skills.has(saved_attack) and all_skills[saved_attack].ordinary_attack:
		ordinary_attack = saved_attack
	last_zone = data.get("last_zone", "") if data.get("last_zone", "") is String else ""
	last_level = data.get("last_level", "") if data.get("last_level", "") is String else ""
	# V1/V2 zone ids are retained as the first level ids of the first four new zones.
	if last_level.is_empty():
		last_level = last_zone
	var found: bool = false
	for zone: ZoneData in campaign.zones:
		for level: CampaignLevelData in zone.levels:
			if level.id == last_level:
				last_zone = zone.id
				found = true
	if not found:
		last_zone = campaign.zones[0].id
		last_level = campaign.zones[0].levels[0].id


func serialize() -> Dictionary:
	var equipped: Dictionary[String, String] = {}
	for slot: int in equipped_cosmetics:
		equipped[str(slot)] = equipped_cosmetics[slot]
	return {"version": ProfileUtils.SAVE_VERSION, "coins": coins, "stars": stars.duplicate(),
		"owned_cosmetics": owned_cosmetics.duplicate(), "equipped_cosmetics": equipped,
		"skill_slots": skill_slots.duplicate(), "owned_skills": owned_skills.duplicate(),
		"last_zone": last_zone, "last_level": last_level,
		"encountered_enemies": encountered_enemies.duplicate(), "ordinary_attack": ordinary_attack}


func is_content_unlocked(content: BaseGameData, campaign: CampaignData) -> bool:
	var rule: Dictionary = ProgressionUtils.requirement(content, campaign)
	return rule.is_empty() or stars.get(rule.level.id, 0) >= rule.stars


func is_zone_unlocked(index: int, campaign: CampaignData) -> bool:
	if index < 0 or index >= campaign.zones.size():
		return false
	return incomplete_zone_before(index, campaign) == null


func completed_levels(zone: ZoneData) -> int:
	var completed: int = 0
	for level: CampaignLevelData in zone.levels:
		if stars.get(level.id, 0) > 0:
			completed += 1
	return completed


func incomplete_zone_before(index: int, campaign: CampaignData) -> ZoneData:
	# Check every earlier zone so legacy replays cannot skip unfinished lessons.
	for previous: int in mini(index, campaign.zones.size()):
		var zone: ZoneData = campaign.zones[previous]
		if completed_levels(zone) < zone.levels.size():
			return zone
	return null


func is_level_unlocked(id: String, campaign: CampaignData) -> bool:
	for zone_index: int in campaign.zones.size():
		var zone: ZoneData = campaign.zones[zone_index]
		for level_index: int in zone.levels.size():
			var level: CampaignLevelData = zone.levels[level_index]
			if level.id == id:
				return is_zone_unlocked(zone_index, campaign) and (level_index == 0
					or stars.get(id, 0) > 0
					or stars.get(zone.levels[level_index - 1].id, 0) > 0)
	return false
