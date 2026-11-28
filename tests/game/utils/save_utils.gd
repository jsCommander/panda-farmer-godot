extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	_check_fields()
	_check_current_save()
	_check_pending_island_reveals()
	_check_saved_loadout_uses_content_rarity()
	_check_v5_migration()
	_check_v6_migration()
	_check_v7_migration()
	_check_v8_skill_migration()
	_check_free_ordinary_attack_survives_migration()
	_check_removed_content_migration()
	_check_restore_reclassified_summon()
	_check_restore_reclassified_pet_enhancement()
	_check_learning_history()
	_check_versions()
	_check_import_boundaries()
	await story.finish()


func _check_fields() -> void:
	story.check(SaveUtils.safe_int(-1, 2, 0, 3) == 0 and SaveUtils.safe_int(10, 2, 0, 3) == 3,
		"Saved integer values stay within their allowed range")
	story.check(SaveUtils.safe_int(1.9, 2, 0, 3) == 1, "JSON numbers restore as whole values")
	story.check(SaveUtils.safe_int("3", 2, 0, 3) == 2 and SaveUtils.safe_int(INF, 2, 0, 3) == 2
		and SaveUtils.safe_int(NAN, 2, 0, 3) == 2, "Invalid saved numbers retain their resource default")
	var ids: Array = ["sword", "unknown", "sword", 42, "farmer_hat"]
	story.check(SaveUtils.known_ids(ids, ["sword", "farmer_hat"]) == ["sword", "farmer_hat"]
		and ids.size() == 5, "Saved IDs are filtered and deduplicated without modifying their source")
	story.check(SaveUtils.known_ids(null, ["sword"]).is_empty(), "A missing ID list restores as empty")
	var slots: Array = [{"slot_id": "hand", "item_id": "sword"}, {"slot_id": "head", "item_id": ""},
		{"slot_id": "body", "item_id": 42}, "invalid"]
	story.check(SaveUtils.slot_assignments(slots, "item_id") == {"hand": "sword", "head": ""},
		"Slot restoration retains explicit empty assignments and ignores malformed entries")
	story.check(SaveUtils.slot_assignments(null, "skill_id").is_empty(), "Missing slot assignments restore as empty")
	story.check(SaveUtils.dictionary({"money": 123}) == {"money": 123}
		and SaveUtils.dictionary([]).is_empty() and SaveUtils.dictionary(null).is_empty(),
		"Only saved objects can supply dictionary fields")


func _check_current_save() -> void:
	var player: PlayerData = preload("res://game_data/player/player.tres")
	var item: ItemData = preload("res://game_data/item/forest/rootbreaker.tres")
	var skill: SkillData = preload("res://game_data/skill/lightning.tres")
	var saved: Dictionary = {"version": 10, "player": {"money": 123, "equipment_slots": [
		{"slot_id": "hand", "item_id": "rootbreaker"}], "skill_slots": [{"slot_id": "attack", "skill_id": "mage_lightning"}]},
		"campaign": {"id": "учёба", "owned_item_ids": ["rootbreaker"], "level_ratings": {"forest_nouns": 3}}}
	var original: Dictionary = saved.duplicate(true)
	var migrated: Dictionary = SaveMigration.migrate_save(saved, player, CampaignData.new(), {skill.id: skill}, {item.id: item}, {})
	story.check(migrated == original, "Current save does not need migration")
	migrated.player.money = 0
	story.check(saved == original, "Returned current save owns its nested state independently")


func _check_pending_island_reveals() -> void:
	var first_level: CampaignLevelData = CampaignLevelData.new()
	first_level.id = "first_boss"
	var next_level: CampaignLevelData = CampaignLevelData.new()
	next_level.id = "next_lesson"
	var first: ZoneData = ZoneData.new()
	first.id = "first"
	first.levels = [first_level]
	var next: ZoneData = ZoneData.new()
	next.id = "next"
	next.levels = [next_level]
	var template: CampaignData = CampaignData.new()
	template.zones = [first, next]
	var source: Dictionary = {"level_ratings": {"first_boss": 1},
		"pending_zone_reveal_ids": ["next", "next", "first", "removed"]}
	var state: CampaignData = template.create_state()
	state.restore(source, {}, {}, PlayerData.new(), {})
	story.check(state.pending_zone_reveal_ids == ["next"],
		"Restoration keeps only distinct, unlocked, nonstarter islands awaiting their appearance")
	var restored: CampaignData = template.create_state()
	restored.restore(state.serialize(), {}, {}, PlayerData.new(), {})
	story.check(restored.pending_zone_reveal_ids == ["next"],
		"An unacknowledged island appearance survives a save round trip")
	var copied: CampaignData = state.create_state()
	copied.pending_zone_reveal_ids.clear()
	story.check(state.pending_zone_reveal_ids == ["next"] and template.pending_zone_reveal_ids.is_empty()
		and source.pending_zone_reveal_ids.size() == 4,
		"Runtime appearance queues do not mutate templates, copies or parsed save data")
	state = template.create_state()
	state.restore({"pending_zone_reveal_ids": ["next"], "level_ratings": {}}, {}, {}, PlayerData.new(), {})
	story.check(state.pending_zone_reveal_ids.is_empty(), "A locked island cannot acquire an appearance from corrupt saved data")
	state.restore({"level_ratings": {"first_boss": 1}}, {}, {}, PlayerData.new(), {})
	story.check(state.is_zone_unlocked(1) and state.pending_zone_reveal_ids.is_empty(),
		"Older saves without an appearance queue retain unlocked islands without replaying their discovery")


func _check_saved_loadout_uses_content_rarity() -> void:
	var template: PlayerData = preload("res://game_data/player/player.tres")
	var item: ItemData = preload("res://game_data/item/lab/sample_tongs.tres")
	var skill: SkillData = preload("res://game_data/skill/lab/caustic_splash.tres")
	var player: PlayerData = template.create_state()
	var campaign: CampaignData = CampaignData.new()
	campaign.owned_item_ids = ["lab_sample_tongs"]
	campaign.owned_skill_ids = ["lab_caustic_splash"]
	var saved: Dictionary = {"money": 456, "equipment_slots": [
		{"slot_id": "head", "item_id": ""}, {"slot_id": "hand", "item_id": "lab_sample_tongs"}], "skill_slots": [
		{"slot_id": "basic_attack", "skill_id": ""}, {"slot_id": "attack", "skill_id": "lab_caustic_splash"},
		{"slot_id": "support", "skill_id": ""}, {"slot_id": "ultimate", "skill_id": ""},
		{"slot_id": "tactic", "skill_id": ""}], "question_progress": {}, "topic_last_practiced_at": {}}
	player.restore(saved, campaign, {item.id: item}, {skill.id: skill})
	story.check(player.money == 456 and player.equipment_slot("hand").item_id == "lab_sample_tongs"
		and player.skill_slot("attack").skill == skill and skill.rarity == Constants.Rarity.EPIC
		and item.rarity == Constants.Rarity.EPIC,
		"A save without rarity metadata retains paid equipment and skill assignments with rarity from authored content")
	story.check(player.serialize() == saved and campaign.owned_item_ids == ["lab_sample_tongs"]
		and campaign.owned_skill_ids == ["lab_caustic_splash"],
		"Saving an epic loadout preserves the ID-only schema and ownership without copying rarity or archetypes into the profile")


func _check_v5_migration() -> void:
	var player: PlayerData = preload("res://game_data/player/player.tres")
	var campaign: CampaignData = preload("res://game_data/campaign/main_campaign.tres")
	var lightning: SkillData = preload("res://game_data/skill/lightning.tres")
	var item: ItemData = preload("res://game_data/item/forest/rootbreaker.tres")
	var saved: Dictionary = {"version": 5, "coins": 123, "owned_cosmetics": ["rootbreaker"],
		"equipped_cosmetics": {"1": "rootbreaker"}, "owned_skills": ["lightning"],
		"skill_slots": ["lightning", "heal", "meteor"], "ordinary_attack": "basic_attack",
		"stars": {"meadow": 3}, "last_level": "pastures"}
	var before: Dictionary = saved.duplicate(true)
	var v6: Dictionary = SaveMigration.migrate_v5_to_v6(saved, player, campaign, {"lightning": lightning})
	story.check(v6.version == 6 and v6.player.money == 123 and v6.player.basic_attack_id == "basic_attack"
		and v6.campaign.owned_item_ids == ["rootbreaker"], "The explicit V5 to V6 step separates the wallet and campaign purchases")
	var migrated: Dictionary = SaveMigration.migrate_save(saved, player, campaign, {"mage_lightning": lightning}, {item.id: item}, {})
	story.check(migrated.version == 10 and migrated.player.money == 123, "Old save keeps its wallet in the current format")
	story.check(migrated.campaign.owned_item_ids == ["rootbreaker"] and migrated.campaign.owned_skill_ids == ["mage_lightning"], "Migration keeps paid item and skill ownership for current content")
	story.check(migrated.player.equipment_slots == [{"slot_id": "hand", "item_id": "rootbreaker"}]
		and SaveUtils.slot_assignments(migrated.player.skill_slots, "skill_id").get("attack") == "mage_lightning", "Migration keeps concrete equipment and skill assignments")
	story.check(migrated.campaign.level_ratings == {"forest_nouns": 3}
		and migrated.campaign.last_level_id == "robots_nouns", "Migration keeps completed lessons and renames the last location")
	story.check(saved == before, "Migration does not modify its parsed input")
	var imported: Dictionary = SaveUtils.prepare_import(saved, player, campaign, {item.id: item}, {lightning.id: lightning}, {})
	story.check(imported.error.is_empty() and imported.source_version == 5 and imported.data.version == SaveMigration.SAVE_VERSION
		and imported.data.player.money == 123, "The external import boundary also accepts and migrates the distinct flat V5 schema")
	v6.campaign.owned_item_ids.clear()
	story.check(saved.owned_cosmetics == ["rootbreaker"], "The V6 result owns its arrays independently from the V5 source")


func _check_v6_migration() -> void:
	var player: PlayerData = preload("res://game_data/player/player.tres")
	var saved: Dictionary = {"version": 6, "player": {"money": 123, "basic_attack_id": "basic_attack",
		"equipment_slots": [{"slot_id": "hand", "item_id": "sword"}]},
		"campaign": {"owned_item_ids": ["sword"], "level_ratings": {"meadow": 3, "forest_nouns": 1},
			"last_level_id": "numbers_subtraction", "encountered_enemy_ids": ["numbers_boss"]}}
	var before: Dictionary = saved.duplicate(true)
	var migrated: Dictionary = SaveMigration.migrate_v6_to_v7(saved, player)
	story.check(migrated.version == 7 and migrated.player.money == 123
		and migrated.campaign.owned_item_ids == ["sword"], "V6 migration keeps money and purchases")
	story.check(migrated.campaign.level_ratings == {"forest_nouns": 3}
		and migrated.campaign.last_level_id == "necropolis_adjectives", "Renamed duplicate results retain the best rating and last location")
	story.check(SaveUtils.slot_assignments(migrated.player.skill_slots, "skill_id").get("basic_attack") == "basic_attack"
		and migrated.campaign.encountered_enemy_ids == ["necropolis_boss"], "Migration preserves the ordinary attack and encountered boss")
	story.check(saved == before, "V6 migration does not mutate its input")


func _check_v7_migration() -> void:
	var saved: Dictionary = {"version": 7, "player": {"money": 321, "equipment_slots": [
		{"slot_id": "hand", "item_id": "sword"}], "skill_slots": [{"slot_id": "attack", "skill_id": "lightning"}]},
		"campaign": {"owned_item_ids": ["sword"], "level_ratings": {"forest_nouns": 3}, "last_level_id": "forest_math"}}
	var before: Dictionary = saved.duplicate(true)
	var migrated: Dictionary = SaveMigration.migrate_v7_to_v8(saved)
	story.check(migrated.version == 8 and migrated.player.money == 321 and migrated.campaign == saved.campaign,
		"V7 keeps the wallet, campaign, purchases and location in V8")
	story.check(migrated.player.equipment_slots == saved.player.equipment_slots
		and migrated.player.skill_slots == saved.player.skill_slots
		and migrated.player.question_progress == {} and migrated.player.topic_last_practiced_at == {},
		"V7 keeps equipment and skills and starts learning without invented answers")
	story.check(saved == before, "V7 migration does not change its source")


func _check_restore_reclassified_summon() -> void:
	var template: PlayerData = preload("res://game_data/player/player.tres")
	var summon: SkillData = preload("res://game_data/skill/common/basic_summon.tres")
	var fireball: SkillData = preload("res://game_data/skill/fireball.tres")
	var shield: SkillData = preload("res://game_data/skill/common/arcane_shield.tres")
	var skills: Dictionary[String, SkillData] = {summon.id: summon, fireball.id: fireball, shield.id: shield}
	var campaign: CampaignData = CampaignData.new()
	campaign.owned_skill_ids = [summon.id, fireball.id, shield.id]
	var source: Dictionary = {"version": 9, "player": {"money": 876, "skill_slots": [
		{"slot_id": "attack", "skill_id": "summoner_first_helper"}], "question_progress": {
		"en.apple": {"shown_count": 5, "correct_count": 3, "last_checked_at": 123}},
		"topic_last_practiced_at": {"fruit": 123}}, "campaign": {
		"owned_skill_ids": ["summoner_first_helper", "mage_fireball", "mage_arcane_shield"],
		"level_ratings": {"forest_math": 3}}}
	var original: Dictionary = source.duplicate(true)
	var saved: Dictionary = SaveMigration.migrate_save(source, template, campaign, skills, {}, {})
	var player: PlayerData = template.create_state()
	player.restore(saved.player, campaign, {}, skills)
	story.check(player.skill_slot("tactic").skill == summon and player.skill_slot("attack").skill == fireball,
		"A saved summon moves from attack to unspecified support while the owned default attack remains usable")
	story.check(player.money == 876 and player.serialize().question_progress == source.player.question_progress
		and player.topic_last_practiced_at == {"fruit": 123} and saved.campaign == original.campaign,
		"Restoring a reclassified summon keeps money, ownership, lesson results and learning history")
	var round_trip: Dictionary = player.serialize()
	var restored: PlayerData = template.create_state()
	restored.restore(round_trip, campaign, {}, skills)
	story.check(restored.serialize() == round_trip, "A relocated summon stays in support after another save round trip")
	var legacy: Dictionary = source.duplicate(true)
	legacy.version = 8
	legacy.player.skill_slots[0].skill_id = "basic_summon"
	legacy.campaign.owned_skill_ids = ["basic_summon", "fireball", "arcane_shield"]
	var migrated: Dictionary = SaveMigration.migrate_save(legacy, template, campaign, skills, {}, {})
	story.check(SaveUtils.slot_assignments(migrated.player.skill_slots, "skill_id").get("tactic") == summon.id
		and migrated.campaign.owned_skill_ids == ["summoner_first_helper", "mage_fireball", "mage_arcane_shield"]
		and migrated.player.money == 876 and legacy.player.skill_slots[0].skill_id == "basic_summon",
		"A V8 summon keeps its purchase under the current ID and migrates directly into support")
	saved.player.skill_slots.append({"slot_id": "tactic", "skill_id": "mage_arcane_shield"})
	player = template.create_state()
	player.restore(saved.player, campaign, {}, skills)
	story.check(player.skill_slot("tactic").skill == shield and player.skill_slot("attack").skill == fireball
		and campaign.owned_skill_ids.has(summon.id) and not player.is_skill_equipped(summon.id),
		"An occupied compatible support assignment survives; the summon remains owned without occupying attack")
	saved.player.skill_slots[1].skill_id = ""
	player = template.create_state()
	player.restore(saved.player, campaign, {}, skills)
	story.check(player.skill_slot("tactic").skill == null and campaign.owned_skill_ids.has(summon.id),
		"An explicitly empty support slot remains empty without losing the purchased summon")
	saved.player.skill_slots.resize(1)
	campaign.owned_skill_ids = [fireball.id, shield.id]
	player = template.create_state()
	player.restore(saved.player, campaign, {}, skills)
	story.check(player.skill_slot("tactic").skill == shield and not player.is_skill_equipped(summon.id),
		"A saved summon cannot be relocated or granted without ownership")
	story.check(source == original and template.skill_slot("attack").skill == fireball
		and template.skill_slot("tactic").skill == shield,
		"Restoration never rewrites the input save or shared player template")


func _check_restore_reclassified_pet_enhancement() -> void:
	var template: PlayerData = preload("res://game_data/player/player.tres")
	var enhancement: SkillData = preload("res://game_data/skill/space/stellar_resonance.tres")
	var summon: SkillData = preload("res://game_data/skill/space/little_spark.tres")
	var fireball: SkillData = preload("res://game_data/skill/fireball.tres")
	var shield: SkillData = preload("res://game_data/skill/common/arcane_shield.tres")
	var skills: Dictionary[String, SkillData] = {
		enhancement.id: enhancement, summon.id: summon, fireball.id: fireball, shield.id: shield}
	var campaign: CampaignData = CampaignData.new()
	campaign.owned_skill_ids = [enhancement.id, summon.id, fireball.id, shield.id]
	var source: Dictionary = {"money": 876, "skill_slots": [
		{"slot_id": "tactic", "skill_id": "summoner_stellar_resonance"}]}
	var original: Dictionary = source.duplicate(true)
	var player: PlayerData = template.create_state()
	player.restore(source, campaign, {}, skills)
	story.check(player.skill_slot("attack").skill == enhancement and player.skill_slot("tactic").skill == shield,
		"An owned pet enhancement moves into unspecified attack without replacing the default support")
	var round_trip: Dictionary = player.serialize()
	var restored: PlayerData = template.create_state()
	restored.restore(round_trip, campaign, {}, skills)
	story.check(restored.serialize() == round_trip and restored.money == 876 and source == original,
		"A relocated paid pet enhancement keeps its assignment and wallet without changing the loaded source")
	source.skill_slots.append({"slot_id": "attack", "skill_id": "mage_fireball"})
	player = template.create_state()
	player.restore(source, campaign, {}, skills)
	story.check(player.skill_slot("attack").skill == fireball and not player.is_skill_equipped(enhancement.id)
		and campaign.owned_skill_ids.has(enhancement.id),
		"An explicit compatible attack wins without losing the purchased enhancement")
	source.skill_slots[1].skill_id = ""
	player = template.create_state()
	player.restore(source, campaign, {}, skills)
	story.check(player.skill_slot("attack").skill == null and campaign.owned_skill_ids.has(enhancement.id),
		"An explicitly empty attack remains empty instead of auto-equipping the old pet enhancement")
	var legacy: Dictionary = {"version": 8, "player": {"money": 876, "skill_slots": [
		{"slot_id": "attack", "skill_id": "space_satellite"},
		{"slot_id": "ultimate", "skill_id": "space_stellar_resonance"}]}, "campaign": {
		"owned_skill_ids": ["space_satellite", "space_stellar_resonance", "fireball", "arcane_shield"],
		"unlocked_skill_ids": ["space_stellar_resonance"], "level_ratings": {"space_math": 3}}}
	var legacy_original: Dictionary = legacy.duplicate(true)
	var migrated: Dictionary = SaveMigration.migrate_save(legacy, template, campaign, skills, {}, {})
	player = template.create_state()
	player.restore(migrated.player, campaign, {}, skills)
	story.check(player.skill_slot("attack").skill == enhancement and player.skill_slot("tactic").skill == summon
		and migrated.campaign.owned_skill_ids == ["summoner_star_spark", "summoner_stellar_resonance",
			"mage_fireball", "mage_arcane_shield"]
		and migrated.campaign.unlocked_skill_ids == ["summoner_stellar_resonance"]
		and migrated.campaign.level_ratings == {"space_math": 3} and player.money == 876,
		"The old summon and ultimate pet enhancement migrate into separate slots without repurchasing either skill")
	story.check(legacy == legacy_original
		and template.skill_slot("attack").skill == fireball and template.skill_slot("tactic").skill == shield,
		"Restoring pet enhancements leaves the legacy source and shared player template unchanged")


func _check_learning_history() -> void:
	var history: QuestionProgress = QuestionProgress.new()
	history.restore({"shown_count": 10, "correct_count": 8, "last_checked_at": 123})
	var player: PlayerData = PlayerData.new()
	player.question_progress["en.apple"] = history
	player.topic_last_practiced_at["fruit"] = 123
	var saved: Dictionary = player.serialize()
	var restored: PlayerData = PlayerData.new()
	restored.restore(saved, CampaignData.new(), {}, {})
	story.check(restored.question_progress["en.apple"].serialize() == {
		"shown_count": 10, "correct_count": 8, "last_checked_at": 123}
		and restored.topic_last_practiced_at == {"fruit": 123}, "Learning counters and practice times survive a save round trip")
	var independent: PlayerData = player.create_state()
	independent.question_progress["en.apple"].record(false, 456)
	independent.topic_last_practiced_at["fruit"] = 456
	story.check(player.question_progress["en.apple"].shown_count == 10 and player.topic_last_practiced_at["fruit"] == 123,
		"A live player copy owns independent learning counters and dates")
	restored.restore({"question_progress": {"broken": "not an object", "negative": {
		"shown_count": -10, "correct_count": 20, "last_checked_at": -1}, "too_many_correct": {
		"shown_count": 3, "correct_count": 100, "last_checked_at": 17}, "wrong_types": {
		"shown_count": "10", "correct_count": INF, "last_checked_at": NAN}, 42: {}},
		"topic_last_practiced_at": {"fruit": -2, "invalid": "yesterday", 42: 7}}, CampaignData.new(), {}, {})
	story.check(not restored.question_progress.has("broken") and not restored.question_progress.has("42")
		and restored.question_progress["negative"].serialize() == {"shown_count": 0, "correct_count": 0, "last_checked_at": 0},
		"Malformed history is ignored and negative counts cannot create fictitious answers")
	story.check(restored.question_progress["too_many_correct"].correct_count == 3
		and restored.question_progress["wrong_types"].shown_count == 0
		and restored.topic_last_practiced_at == {"fruit": 0, "invalid": 0}, "Restoration clamps correct counts and validates timestamps")


func _check_versions() -> void:
	story.check(SaveMigration.is_supported_save({"version": 5})
		and SaveMigration.is_supported_save({"version": 6.0, "player": {}, "campaign": {}})
		and SaveMigration.is_supported_save({"version": 7.0, "player": {}, "campaign": {}})
		and SaveMigration.is_supported_save({"version": 8.0, "player": {}, "campaign": {}})
		and SaveMigration.is_supported_save({"version": 9.0, "player": {}, "campaign": {}})
		and SaveMigration.is_current_save({"version": 10.0, "player": {}, "campaign": {}}),
		"V5 through V10 remain readable, including version numbers parsed from JSON")
	for saved: Dictionary in [{}, {"version": 11}, {"version": "10"}, {"version": 6.5},
		{"version": INF}, {"version": 6, "player": []}, {"version": 7, "player": {}, "campaign": []}]:
		story.check(not SaveMigration.is_supported_save(saved)
			and SaveMigration.migrate_save(saved, PlayerData.new(), CampaignData.new(), {}, {}, {}).is_empty(),
			"Unsupported versions and malformed sections cannot be migrated: " + str(saved))


func _check_import_boundaries() -> void:
	var player: PlayerData = PlayerData.new()
	player.money = 123
	var campaign: CampaignData = CampaignData.new()
	campaign.id = "transfer_fixture"
	var source: Dictionary = {"version": SaveMigration.SAVE_VERSION, "player": player.serialize(), "campaign": campaign.serialize()}
	var parsed: Dictionary = SaveUtils.parse_json(SaveUtils.export_json(source))
	story.check(parsed.error.is_empty() and parsed.data == JSON.parse_string(JSON.stringify(source)), "Transfer JSON retains the complete profile in parsed JSON types")
	for text: String in ["{broken", "[]", " ".repeat(SaveUtils.MAX_FILE_BYTES + 1)]:
		var invalid: Dictionary = SaveUtils.parse_json(text)
		story.check(not invalid.error.is_empty() and invalid.data.is_empty(), "Invalid JSON, non-object roots and oversized input report recoverable import errors")
	var prepared: Dictionary = SaveUtils.prepare_import(parsed.data, player, campaign, {}, {}, {})
	story.check(prepared.error.is_empty() and prepared.data == source and prepared.source_version == SaveMigration.SAVE_VERSION,
		"A current transfer normalizes without changing its wallet or format")
	var invalid: Dictionary = source.duplicate(true)
	invalid.player.money = -1
	story.check(not SaveUtils.prepare_import(invalid, player, campaign, {}, {}, {}).error.is_empty(), "A corrupt wallet cannot replace progress through import")
	invalid = source.duplicate(true)
	invalid.player.skill_slots = [{"slot_id": "attack", "skill_id": ""}, {"slot_id": "attack", "skill_id": ""}]
	story.check(not SaveUtils.prepare_import(invalid, player, campaign, {}, {}, {}).error.is_empty(), "Duplicate slot assignments are rejected at the import boundary")
	invalid = source.duplicate(true)
	invalid.campaign.id = "another_campaign"
	story.check(SaveUtils.prepare_import(invalid, player, campaign, {}, {}, {}).error.contains("другой кампании"), "A different campaign requires rejection, not a silent progress reset")
	invalid = source.duplicate(true)
	invalid.player.question_progress = []
	story.check(not SaveUtils.prepare_import(invalid, player, campaign, {}, {}, {}).error.is_empty(), "Import does not silently discard a malformed learning-history section")
	story.check(source.player.money == 123 and source.player.skill_slots.is_empty(), "Transfer validation leaves its source unchanged")


func _check_v8_skill_migration() -> void:
	var player: PlayerData = preload("res://game_data/player/player.tres")
	var shield: SkillData = preload("res://game_data/skill/common/arcane_shield.tres")
	var lightning: SkillData = preload("res://game_data/skill/lightning.tres")
	var attack: SkillData = preload("res://game_data/skill/basic_attack.tres")
	var skills: Dictionary[String, SkillData] = {shield.id: shield, lightning.id: lightning, attack.id: attack}
	var source: Dictionary = {"version": 8, "player": {"money": 876, "question_progress": {
		"en.apple": {"shown_count": 5, "correct_count": 3, "last_checked_at": 123}},
		"topic_last_practiced_at": {"fruit": 123}, "skill_slots": [
		{"slot_id": "attack", "skill_id": "lightning"}, {"slot_id": "support", "skill_id": "arcane_shield"},
		{"slot_id": "basic_attack", "skill_id": "basic_attack"}]},
		"campaign": {"owned_skill_ids": ["lightning", "arcane_shield", "basic_attack"],
			"unlocked_skill_ids": ["lightning", "arcane_shield"], "level_ratings": {"forest_math": 3}}}
	var original: Dictionary = source.duplicate(true)
	var result: Dictionary = SaveMigration.migrate_save(source, player, CampaignData.new(), skills, {}, {})
	var assignments: Dictionary[String, String] = SaveUtils.slot_assignments(result.player.skill_slots, "skill_id")
	story.check(result.version == 10 and result.player.money == 876 and result.campaign.level_ratings == {"forest_math": 3},
		"Skill migration retains the wallet and all earned lesson ratings")
	story.check(result.player.question_progress == source.player.question_progress
		and result.player.topic_last_practiced_at == {"fruit": 123},
		"V8 skill migration retains the existing learning history and practice timestamps")
	story.check(result.campaign.owned_skill_ids == ["mage_lightning", "mage_arcane_shield", "warrior_strike"],
		"Old owned skill IDs become their semantic replacements without repurchasing")
	story.check(assignments.get("attack") == "mage_lightning" and assignments.get("tactic") == "mage_arcane_shield"
		and assignments.get("basic_attack") == "warrior_strike",
		"A former support buff moves to the new tactic slot while attack and ordinary assignments survive")
	story.check(source == original, "Skill migration never mutates the loaded save object")


func _check_free_ordinary_attack_survives_migration() -> void:
	var template: PlayerData = preload("res://game_data/player/player.tres")
	var attack: SkillData = preload("res://game_data/skill/basic_attack.tres")
	var paid_attack: SkillData = preload("res://game_data/skill/forest/root_tap.tres")
	var fireball: SkillData = preload("res://game_data/skill/fireball.tres")
	var skills: Dictionary[String, SkillData] = {attack.id: attack, paid_attack.id: paid_attack, fireball.id: fireball}
	var source: Dictionary = {"version": 8, "player": {"money": 876, "skill_slots": [
		{"slot_id": "basic_attack", "skill_id": "basic_attack"}]}, "campaign": {
		"owned_skill_ids": ["fireball"], "unlocked_skill_ids": ["basic_attack"]}}
	var original: Dictionary = source.duplicate(true)
	var campaign: CampaignData = CampaignData.new()
	var migrated: Dictionary = SaveMigration.migrate_save(source, template, campaign, skills, {}, {})
	campaign.owned_skill_ids.assign(migrated.campaign.owned_skill_ids)
	var player: PlayerData = template.create_state()
	player.restore(migrated.player, campaign, {}, skills)
	story.check(migrated.campaign.owned_skill_ids == ["mage_fireball", "warrior_strike"]
		and migrated.campaign.unlocked_skill_ids == ["warrior_strike"]
		and player.skill_slot("basic_attack").skill == attack and player.money == 876,
		"An explicitly selected free ordinary attack that still exists keeps ownership and selection")
	story.check(source == original, "Recovering legacy ordinary-attack ownership does not change the loaded source")
	source.player.skill_slots[0].skill_id = ""
	migrated = SaveMigration.migrate_save(source, template, campaign, skills, {}, {})
	story.check(migrated.campaign.owned_skill_ids == ["mage_fireball"]
		and SaveUtils.slot_assignments(migrated.player.skill_slots, "skill_id").get("basic_attack") == "",
		"An explicit empty ordinary slot stays empty and does not grant an unassigned attack")
	source.player.skill_slots[0].skill_id = "warrior_root_tap"
	migrated = SaveMigration.migrate_save(source, template, campaign, skills, {}, {})
	story.check(migrated.campaign.owned_skill_ids == ["mage_fireball"],
		"A saved but unowned paid ordinary attack is not granted by the legacy free-attack recovery")


func _check_removed_content_migration() -> void:
	var template: PlayerData = preload("res://game_data/player/player.tres")
	var item: ItemData = preload("res://game_data/item/forest/rootbreaker.tres")
	var skill: SkillData = preload("res://game_data/skill/lightning.tres")
	var enemy: EnemyData = preload("res://game_data/enemy/forest_goblin.tres")
	var monster_action: SkillData = preload("res://game_data/skill/monsters/magic_projectile.tres")
	var skills: Dictionary[String, SkillData] = {skill.id: skill, monster_action.id: monster_action}
	var items: Dictionary[String, ItemData] = {item.id: item}
	var enemies: Dictionary[String, EnemyData] = {enemy.id: enemy}
	var source: Dictionary = {"version": 9, "player": {"money": 876, "equipment_slots": [
		{"slot_id": "hand", "item_id": "rootbreaker"}, {"slot_id": "head", "item_id": "farmer_hat"}],
		"skill_slots": [{"slot_id": "attack", "skill_id": "mage_lightning"},
			{"slot_id": "basic_attack", "skill_id": "mage_magic_bolt"},
			{"slot_id": "tactic", "skill_id": "warrior_battle_cry"}, {"slot_id": "support", "skill_id": ""}],
		"question_progress": {"apple": {"shown_count": 5, "correct_count": 3, "last_checked_at": 123}},
		"topic_last_practiced_at": {"forest_nouns": 123, "food": 100}}, "campaign": {
		"id": "learning_campaign", "owned_item_ids": ["sword", "rootbreaker"],
		"unlocked_item_ids": ["rootbreaker", "farmer_hat"],
		"owned_skill_ids": ["mage_lightning", "mage_magic_bolt", "warrior_battle_cry", "monster_magic_projectile"],
		"unlocked_skill_ids": ["mage_lightning", "poisoner_poison_needle"],
		"encountered_enemy_ids": ["forest_goblin", "numbers_ruler"], "visited_zone_ids": ["forest"],
		"level_ratings": {"forest_nouns": 3}, "last_level_id": "forest_math"}}
	var original: Dictionary = source.duplicate(true)
	var migrated: Dictionary = SaveMigration.migrate_save(source, template, CampaignData.new(), skills, items, enemies)
	story.check(migrated.version == 10 and migrated.campaign.owned_item_ids == ["rootbreaker"]
		and migrated.campaign.unlocked_item_ids == ["rootbreaker"]
		and migrated.campaign.owned_skill_ids == ["mage_lightning"]
		and migrated.campaign.unlocked_skill_ids == ["mage_lightning"]
		and migrated.campaign.encountered_enemy_ids == ["forest_goblin"],
		"V9 removes absent items, cards and enemies, and never retains a monster action as player ownership")
	var assignments: Dictionary[String, String] = SaveUtils.slot_assignments(migrated.player.skill_slots, "skill_id")
	story.check(migrated.player.equipment_slots == [{"slot_id": "hand", "item_id": "rootbreaker"},
		{"slot_id": "head", "item_id": ""}] and assignments == {
		"attack": "mage_lightning", "basic_attack": "", "tactic": "", "support": ""},
		"Removed equipment and cards leave explicitly empty slots without replacements")
	var campaign: CampaignData = CampaignData.new()
	campaign.owned_skill_ids = [skill.id]
	campaign.owned_item_ids = [item.id]
	var player: PlayerData = template.create_state()
	player.restore(migrated.player, campaign, items, skills)
	story.check(player.equipment_slot("head").item_id.is_empty() and player.skill_slot("basic_attack").skill == null
		and player.skill_slot("tactic").skill == null and player.skill_slot("support").skill == null
		and player.skill_slot("attack").skill == skill and player.equipment_slot("hand").item_id == item.id,
		"Restoration does not refill removed assignments with starter cards or disturb compatible live equipment")
	story.check(migrated.player.money == 876 and migrated.player.question_progress == original.player.question_progress
		and migrated.player.topic_last_practiced_at == original.player.topic_last_practiced_at
		and migrated.campaign.visited_zone_ids == original.campaign.visited_zone_ids
		and migrated.campaign.level_ratings == original.campaign.level_ratings
		and migrated.campaign.last_level_id == original.campaign.last_level_id and source == original,
		"Cleanup keeps the wallet without refunds, progression and all learning history without mutating its source")
	story.check(SaveMigration.migrate_save(migrated, template, campaign, skills, items, enemies) == migrated,
		"Repeating current-format cleanup is idempotent")
	var legacy: Dictionary = source.duplicate(true)
	legacy.version = 8
	legacy.player.skill_slots[1].skill_id = "magic_projectile"
	legacy.player.skill_slots[2].skill_id = "root_wave"
	legacy.campaign.owned_skill_ids = ["lightning", "magic_projectile", "root_wave"]
	migrated = SaveMigration.migrate_save(legacy, template, campaign, skills, items, enemies)
	assignments = SaveUtils.slot_assignments(migrated.player.skill_slots, "skill_id")
	story.check(migrated.campaign.owned_skill_ids == ["mage_lightning"]
		and assignments.get("basic_attack") == "" and assignments.get("tactic") == "",
		"Earlier migrations also remove obsolete legacy cards without granting or substituting them")
