class_name SaveMigration extends RefCounted

# --- Constants ---

const LANGUAGE_PROFILES_VERSION: int = 12
const SAVE_VERSION: int = 14
const LEGACY_SKILL_SLOTS: Dictionary[String, String] = {
	"attack": "card_1", "support": "card_2", "ultimate": "card_3", "fourth": "card_4", "tactic": "pet",
}
## В старых профилях эти атаки покупались отдельно и входят в возврат до V13.
const LEGACY_LIBRARY_ATTACKS: Array[String] = ["library_paladin_attack", "library_mage_attack"]
## Historical reward IDs and their individual V10 star thresholds, before item reconciliation.
const V10_REWARDS: Dictionary[String, Dictionary] = {
	"forest_adjectives": {"thicket_staff": 2, "warrior_power_strike": 3},
	"forest_boss": {"poisoner_contagion": 3},
	"forest_gaps": {"druid_wreath": 2},
	"forest_math": {"bark_guard": 2, "common_pet_heal": 3},
	"forest_nouns": {"rootbreaker": 2, "warrior_root_tap": 3},
	"forest_quiz": {"grove_call": 2, "summoner_grove_bond": 3},
	"forest_verbs": {"shepherd_hood": 2, "summoner_first_helper": 3},
	"robots_adjectives": {"robots_tesla_coil": 2, "warrior_armor_piercing_strike": 3},
	"robots_boss": {"warrior_blade_whirlwind": 3},
	"robots_gaps": {"robots_capacitor_crown": 2},
	"robots_math": {"robots_grounded_helmet": 2, "common_shield": 3},
	"robots_nouns": {"robots_electro_hammer": 2, "mage_spark_bolt": 3},
	"robots_quiz": {"robots_drone_remote": 2, "mage_lightning": 3},
	"robots_verbs": {"robots_operator_helmet": 2, "summoner_robot_spark": 3},
	"ocean_adjectives": {"ocean_tide_wand": 2, "warrior_battering_ram": 3},
	"ocean_boss": {"mage_ice_storm": 3},
	"ocean_gaps": {"ocean_pearl_crown": 2},
	"ocean_math": {"ocean_shell_helmet": 2, "common_party_heal": 3},
	"ocean_nouns": {"ocean_anchor_hammer": 2, "mage_coral_surge": 3},
	"ocean_quiz": {"ocean_summoning_shell": 2, "mage_tidal_wave": 3},
	"ocean_verbs": {"ocean_depths_crown": 2, "summoner_crab": 3},
	"space_adjectives": {"space_stellar_staff": 2, "mage_starfall": 3},
	"space_boss": {"mage_collapse": 3},
	"space_gaps": {"space_constellation_crown": 2},
	"space_math": {"space_astronaut_helmet": 2, "common_frozen_time": 3},
	"space_nouns": {"space_meteor_hammer": 2, "mage_orbital_pulse": 3},
	"space_quiz": {"space_orbital_beacon": 2, "summoner_stellar_resonance": 3},
	"space_verbs": {"space_navigator_helmet": 2, "summoner_star_spark": 3},
	"necropolis_adjectives": {"necropolis_soul_staff": 2, "poisoner_caustic_spores": 3},
	"necropolis_boss": {"summoner_dark_power": 3},
	"necropolis_gaps": {"necropolis_spirit_crown": 2},
	"necropolis_math": {"necropolis_bone_helmet": 2, "common_lantern_light": 3},
	"necropolis_nouns": {"necropolis_bone_hammer": 2, "poisoner_bone_splinter": 3},
	"necropolis_quiz": {"necropolis_necromancer_lantern": 2, "summoner_pet_strength": 3},
	"necropolis_verbs": {"necropolis_soul_keeper_hood": 2, "summoner_skeleton": 3},
	"district_adjectives": {"district_antenna_wand": 2, "district_shoulder_bash": 3},
	"district_boss": {"district_yard_rush": 3},
	"district_gaps": {"district_coil_beanie": 2},
	"district_math": {"district_flat_cap": 2, "district_thermos_tea": 3},
	"district_nouns": {"district_courtyard_bat": 2, "district_turning_punch": 3},
	"district_quiz": {"district_cassette_radio": 2, "district_seed_husks": 3},
	"district_verbs": {"district_ushanka": 2, "district_yard_pigeon": 3},
	"lava_adjectives": {"lava_lava_wand": 2, "lava_slag_fist": 3},
	"lava_boss": {"lava_eruption": 3},
	"lava_gaps": {"lava_amber_crown": 2},
	"lava_math": {"lava_basalt_helmet": 2, "lava_obsidian_barrier": 3},
	"lava_nouns": {"lava_basalt_hammer": 2, "lava_ember_tap": 3},
	"lava_quiz": {"lava_ember_lantern": 2, "lava_ash_vortex": 3},
	"lava_verbs": {"lava_volcanic_hood": 2, "lava_coal_helper": 3},
	"dinosaurs_adjectives": {"dinosaurs_amber_staff": 2, "dinosaurs_tail_sweep": 3},
	"dinosaurs_boss": {"dinosaurs_primal_roar": 3},
	"dinosaurs_gaps": {"dinosaurs_amber_crown": 2},
	"dinosaurs_math": {"dinosaurs_horn_helmet": 2, "dinosaurs_amber_rest": 3},
	"dinosaurs_nouns": {"dinosaurs_bone_club": 2, "dinosaurs_claw_tap": 3},
	"dinosaurs_quiz": {"dinosaurs_fern_scepter": 2, "dinosaurs_fern_spores": 3},
	"dinosaurs_verbs": {"dinosaurs_jungle_hood": 2, "dinosaurs_hatchling": 3},
	"ice_adjectives": {"ice_snowflake_staff": 2, "ice_glacier_lance": 3},
	"ice_boss": {"ice_avalanche": 3},
	"ice_gaps": {"ice_snow_crown": 2},
	"ice_math": {"ice_ice_helmet": 2, "ice_whiteout": 3},
	"ice_nouns": {"ice_glacier_hammer": 2, "ice_frost_shard": 3},
	"ice_quiz": {"ice_aurora_scepter": 2, "ice_aurora_wave": 3},
	"ice_verbs": {"ice_polar_hood": 2, "ice_snow_fox": 3},
	"lab_adjectives": {"lab_coil_probe": 2, "lab_pressure_burst": 3},
	"lab_boss": {"lab_quarantine": 3},
	"lab_gaps": {"lab_lab_visor": 2},
	"lab_math": {"lab_safety_helmet": 2, "lab_safety_screen": 3},
	"lab_nouns": {"lab_sample_tongs": 2, "lab_sample_tap": 3},
	"lab_quiz": {"lab_field_analyzer": 2, "lab_caustic_splash": 3},
	"lab_verbs": {"lab_containment_cap": 2, "lab_khinya": 3},
}
const LEGACY_ITEM_IDS: Dictionary[String, String] = {
	"dinosaurs_bone_club": "lava_basalt_hammer",
	"district_antenna_wand": "necropolis_soul_staff",
	"district_coil_beanie": "district_ushanka",
	"bark_guard": "shepherd_hood",
	"druid_wreath": "shepherd_hood",
	"ice_snow_crown": "ice_polar_hood",
	"ice_snowflake_staff": "dinosaurs_amber_staff",
	"lab_lab_visor": "lab_containment_cap",
	"lab_safety_helmet": "lab_containment_cap",
	"lava_amber_crown": "lava_volcanic_hood",
	"lava_basalt_helmet": "lava_volcanic_hood",
	"necropolis_bone_hammer": "space_meteor_hammer",
	"ocean_pearl_crown": "ocean_depths_crown",
	"ocean_tide_wand": "robots_tesla_coil",
	"robots_electro_hammer": "rootbreaker",
	"robots_operator_helmet": "robots_grounded_helmet",
	"space_astronaut_helmet": "space_navigator_helmet",
	"space_constellation_crown": "space_navigator_helmet",
}

# --- Public ---

static func is_current_save(data: Dictionary) -> bool:
	return is_supported_save(data) and data.version == SAVE_VERSION


static func is_supported_save(data: Dictionary) -> bool:
	var version: Variant = data.get("version")
	if not ((version is int or version is float) \
			and (version == 10 or version == 11 or version == LANGUAGE_PROFILES_VERSION or version == 13 or version == SAVE_VERSION) \
			and data.get("player") is Dictionary and data.get("campaign") is Dictionary):
		return false
	if version < LANGUAGE_PROFILES_VERSION:
		return true
	if not data.get("learning_language") is String or data.learning_language.is_empty() \
			or not data.get("language_profiles") is Dictionary or data.language_profiles.has(data.learning_language):
		return false
	for id: Variant in data.language_profiles:
		var profile: Variant = data.language_profiles[id]
		if id is not String or id.is_empty() or profile is not Dictionary \
				or not profile.get("player") is Dictionary or not profile.get("campaign") is Dictionary:
			return false
	return true


static func migrate_save(data: Dictionary, player: PlayerData, campaign: CampaignData,
		skills: Dictionary, items: Dictionary, enemy_ids: Array[String]) -> Dictionary:
	if not is_supported_save(data):
		return {}
	var reset_library: bool = data.version < 13
	var retained_items: Dictionary = items
	var retained_skills: Dictionary = skills
	if reset_library:
		# Use the existing ownership/unlock/slot cleanup with Library rewards excluded.
		retained_items = items.duplicate()
		retained_skills = skills.duplicate()
		for id: String in CampaignData.LIBRARY_TEMPLATE.equipment_reward_ids:
			retained_items.erase(id)
		for id: String in CampaignData.LIBRARY_TEMPLATE.skill_reward_ids + LEGACY_LIBRARY_ATTACKS:
			retained_skills.erase(id)
	var result: Dictionary = migrate_v10_to_v11(data, campaign, player, retained_skills, retained_items, enemy_ids) \
		if data.version == 10 else _remove_missing_content(data, player, retained_skills, retained_items, enemy_ids, data.version < 14)
	if data.version != SAVE_VERSION:
		result.version = SAVE_VERSION
	var has_language_profiles: bool = data.version >= LANGUAGE_PROFILES_VERSION
	result.learning_language = data.learning_language if has_language_profiles else Constants.DEFAULT_LEARNING_LANGUAGE
	var profiles: Dictionary = data.language_profiles if has_language_profiles else {}
	var cleaned: Dictionary = {}
	for language_id: String in profiles:
		var profile: Dictionary = _remove_missing_content(profiles[language_id], player, retained_skills, retained_items, enemy_ids, data.version < 14)
		if reset_library:
			_refund_library_purchases(profiles[language_id].campaign, profile.player, player.money, items, skills)
			_reset_library_experience(profile.player)
		cleaned[language_id] = profile
	if reset_library:
		_refund_library_purchases(data.campaign, result.player, player.money, items, skills)
		_reset_library_experience(result.player)
	result.language_profiles = cleaned
	return result


static func migrate_v10_to_v11(source: Dictionary, campaign: CampaignData, player: PlayerData,
		skills: Dictionary, items: Dictionary, enemy_ids: Array[String]) -> Dictionary:
	if source.get("version") != 10:
		return {}
	var data: Dictionary = source.duplicate(true)
	var saved: Dictionary = SaveUtils.dictionary(data.get("campaign"))
	var ratings: Dictionary[String, int] = _level_ratings(SaveUtils.dictionary(saved.get("level_ratings")))
	var item_unlocks: Array[String] = SaveUtils.known_ids(saved.get("unlocked_item_ids", []), items.keys() + LEGACY_ITEM_IDS.keys())
	var skill_unlocks: Array[String] = SaveUtils.known_ids(saved.get("unlocked_skill_ids", []), skills.keys())
	for level: CampaignLevelData in campaign.all_levels():
		if ratings.get(level.id, 0) < 2 or not V10_REWARDS.has(level.id):
			continue
		for id: String in V10_REWARDS[level.id]:
			if ratings[level.id] < V10_REWARDS[level.id][id]:
				continue
			if (items.has(id) or LEGACY_ITEM_IDS.has(id)) and not item_unlocks.has(id):
				item_unlocks.append(id)
			elif skills.has(id) and not skill_unlocks.has(id):
				skill_unlocks.append(id)
	var results: Dictionary[String, Constants.LevelState] = {}
	for id: String in ratings:
		results[id] = Constants.LevelState.GOLD if ratings[id] == 3 else Constants.LevelState.COMPLETED if ratings[id] > 0 else Constants.LevelState.UNLOCKED
	saved.level_ratings = results
	if not campaign.zones.is_empty():
		saved.unlocked_item_ids = item_unlocks
		saved.unlocked_skill_ids = skill_unlocks
	data.campaign = saved
	data.version = 11
	return _remove_missing_content(data, player, skills, items, enemy_ids, true)

# --- Private ---

static func _refund_library_purchases(old_campaign: Dictionary, saved_player: Dictionary, default_money: int,
		items: Dictionary, skills: Dictionary) -> void:
	# Save files record ownership, not the price paid. Refund the catalog price once per owned reward.
	var owned_items: Variant = old_campaign.get("owned_item_ids")
	var owned_skills: Variant = old_campaign.get("owned_skill_ids")
	var refund: int = 0
	for id: String in CampaignData.LIBRARY_TEMPLATE.equipment_reward_ids:
		if owned_items is Array and owned_items.has(id) and items.has(id):
			var item: ItemData = items.get(id) as ItemData
			refund += item.price
	for id: String in CampaignData.LIBRARY_TEMPLATE.skill_reward_ids + LEGACY_LIBRARY_ATTACKS:
		if owned_skills is Array and owned_skills.has(id) and skills.has(id):
			var skill: SkillData = skills.get(id) as SkillData
			refund += skill.price
	if refund > 0:
		var money: int = SaveUtils.safe_int(saved_player.get("money"), default_money, 0, Constants.MAX_MONEY)
		saved_player.money = CampaignBalance.money_after_reward(money, refund)


static func _reset_library_experience(saved_player: Dictionary) -> void:
	var legacy_library: Dictionary = SaveUtils.dictionary(saved_player.get("time_library"))
	for state: Dictionary in [saved_player, legacy_library]:
		var equipment_experience: Dictionary = SaveUtils.dictionary(state.get("equipment_experience"))
		for id: String in CampaignData.LIBRARY_TEMPLATE.equipment_reward_ids:
			equipment_experience.erase(id)
		var skill_experience: Dictionary = SaveUtils.dictionary(state.get("skill_experience"))
		for id: String in CampaignData.LIBRARY_TEMPLATE.skill_reward_ids + LEGACY_LIBRARY_ATTACKS:
			skill_experience.erase(id)


static func _remove_missing_content(source: Dictionary, player: PlayerData,
		skills: Dictionary, items: Dictionary, enemy_ids: Array[String], rename_slots: bool) -> Dictionary:
	var data: Dictionary = source.duplicate(true)
	var saved_player: Dictionary = SaveUtils.dictionary(data.get("player"))
	var saved_campaign: Dictionary = SaveUtils.dictionary(data.get("campaign"))
	for field: String in ["owned_item_ids", "unlocked_item_ids"]:
		if saved_campaign.has(field):
			saved_campaign[field] = _known_item_ids(saved_campaign[field], items)
	for field: String in ["owned_skill_ids", "unlocked_skill_ids"]:
		if saved_campaign.has(field):
			saved_campaign[field] = SaveUtils.known_skill_ids(saved_campaign[field], skills)
	if saved_campaign.has("encountered_enemy_ids"):
		saved_campaign.encountered_enemy_ids = SaveUtils.known_ids(saved_campaign.encountered_enemy_ids, enemy_ids)
	if saved_player.has("equipment_slots"):
		var assignments: Dictionary[String, String] = SaveUtils.slot_assignments(saved_player.equipment_slots, "item_id")
		var slots: Array[Dictionary] = []
		for slot_id: String in assignments:
			if player.equipment_slot(slot_id) != null:
				var id: String = LEGACY_ITEM_IDS.get(assignments[slot_id], assignments[slot_id])
				slots.append({"slot_id": slot_id, "item_id": id if items.has(id) else ""})
		saved_player.equipment_slots = slots
	if saved_player.has("skill_slots"):
		var assignments: Dictionary[String, String] = SaveUtils.slot_assignments(saved_player.skill_slots, "skill_id")
		var slots: Array[Dictionary] = []
		for saved_id: String in assignments:
			var slot_id: String = LEGACY_SKILL_SLOTS.get(saved_id, saved_id) if rename_slots else saved_id
			if player.skill_slot(slot_id) != null:
				var id: String = assignments[saved_id]
				slots.append({"slot_id": slot_id, "skill_id": id if SaveUtils.has_player_skill(skills, id) else ""})
		saved_player.skill_slots = slots
	data.player = saved_player
	data.campaign = saved_campaign
	return data


static func _known_item_ids(value: Variant, items: Dictionary) -> Array[String]:
	var result: Array[String] = []
	if value is Array:
		for id: Variant in value:
			if id is not String:
				continue
			var current: String = LEGACY_ITEM_IDS.get(id, id)
			if items.has(current) and not result.has(current):
				result.append(current)
	return result


static func _level_ratings(value: Dictionary) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	for id: Variant in value:
		if id is String:
			result[id] = SaveUtils.safe_int(value[id], 0, 0, 3)
	return result
