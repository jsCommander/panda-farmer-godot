extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	_check_json_round_trip()
	_check_import_preparation()
	_check_v5_migration()
	_check_v6_migration()
	_check_invalid_imports()
	await story.finish()


func _check_json_round_trip() -> void:
	var saved: Dictionary = {"version": 7, "player": {"money": 123, "equipment_slots": [
		{"slot_id": "hand", "item_id": "sword"}], "skill_slots": [{"slot_id": "attack", "skill_id": "lightning"}]},
		"campaign": {"id": "учёба", "owned_item_ids": ["sword"], "level_ratings": {"forest_nouns": 3}}}
	var original: Dictionary = saved.duplicate(true)
	var text: String = SaveUtils.export_json(saved)
	var parsed: Dictionary = SaveUtils.parse_json(text)
	story.check(parsed.error.is_empty() and parsed.data.player.money == 123
		and parsed.data.campaign.id == "учёба" and parsed.data.campaign.level_ratings.forest_nouns == 3
		and parsed.data.player.equipment_slots == [{"slot_id": "hand", "item_id": "sword"}]
		and parsed.data.player.skill_slots == [{"slot_id": "attack", "skill_id": "lightning"}]
		and parsed.data.campaign.owned_item_ids == ["sword"], "JSON round trip preserves the explicit wallet, slots, purchases, ratings and Unicode")
	story.check(text.contains("\n\t") and text.ends_with("\n"), "Export is readable indented JSON")
	var migrated: Dictionary = SaveMigration.migrate_save(saved, PlayerData.new(), CampaignData.new(), {})
	story.check(migrated == original, "Current save does not need migration")
	migrated.player.money = 0
	story.check(saved == original, "Returned current save owns its nested state independently")


func _check_v5_migration() -> void:
	var player: PlayerData = preload("res://game_data/player/player.tres")
	var campaign: CampaignData = preload("res://game_data/campaign/main_campaign.tres")
	var lightning: SkillData = preload("res://game_data/skill/lightning.tres")
	var saved: Dictionary = {"version": 5, "coins": 123, "owned_cosmetics": ["sword"],
		"equipped_cosmetics": {"1": "sword"}, "owned_skills": ["lightning"],
		"skill_slots": ["lightning", "heal", "meteor"], "ordinary_attack": "basic_attack",
		"stars": {"meadow": 3}, "last_level": "pastures"}
	var before: Dictionary = saved.duplicate(true)
	var v6: Dictionary = SaveMigration.migrate_v5_to_v6(saved, player, campaign, {"lightning": lightning})
	story.check(v6.version == 6 and v6.player.money == 123 and v6.player.basic_attack_id == "basic_attack"
		and v6.campaign.owned_item_ids == ["sword"], "The explicit V5 to V6 step separates the wallet and campaign purchases")
	var migrated: Dictionary = SaveMigration.migrate_save(saved, player, campaign, {"lightning": lightning})
	story.check(migrated.version == 7 and migrated.player.money == 123, "Old save keeps its wallet in the current format")
	story.check(migrated.campaign.owned_item_ids == ["sword"] and migrated.campaign.owned_skill_ids == ["lightning"], "Migration keeps paid item and skill ownership")
	story.check(migrated.player.equipment_slots == [{"slot_id": "hand", "item_id": "sword"}]
		and SaveUtils.slot_assignments(migrated.player.skill_slots, "skill_id").get("attack") == "lightning", "Migration keeps concrete equipment and skill assignments")
	story.check(migrated.campaign.level_ratings == {"forest_nouns": 3}
		and migrated.campaign.last_level_id == "robots_nouns", "Migration keeps completed lessons and renames the last location")
	story.check(saved == before, "Migration does not modify its parsed input")
	v6.campaign.owned_item_ids.clear()
	story.check(saved.owned_cosmetics == ["sword"], "The V6 result owns its arrays independently from the V5 source")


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


func _check_invalid_imports() -> void:
	var broken: Dictionary = SaveUtils.parse_json("{\n\"version\": 7,\n\"player\":")
	story.check(not broken.error.is_empty() and broken.data.is_empty() and broken.error.contains("строка"), "Truncated JSON reports the broken line and cannot become an importable profile")
	var array: Dictionary = SaveUtils.parse_json("[]")
	story.check(not array.error.is_empty(), "A JSON array is not a save object")
	var saved: Dictionary = {"version": 7, "player": {"money": 123, "equipment_slots": [],
		"skill_slots": [{"slot_id": "attack", "skill_id": 42}]}, "campaign": {"id": "test"}}
	var before: Dictionary = saved.duplicate(true)
	var result: Dictionary = SaveUtils.prepare_import(saved, PlayerData.new(), CampaignData.new(), {}, {}, {})
	story.check(not result.error.is_empty() and result.data.is_empty() and saved == before, "Malformed slot data is rejected without changing the source")
	var future: Dictionary = SaveUtils.prepare_import({"version": 8}, PlayerData.new(), CampaignData.new(), {}, {}, {})
	story.check(future.error.contains("Неизвестная версия") and future.data.is_empty(), "Future save versions are rejected instead of migrated or reset")
	var oversized: Dictionary = SaveUtils.parse_json(" ".repeat(SaveUtils.MAX_FILE_BYTES + 1))
	story.check(oversized.error.contains("слишком большой"), "Oversized input is rejected before JSON parsing")


func _check_import_preparation() -> void:
	var player: PlayerData = PlayerData.new()
	var campaign: CampaignData = CampaignData.new()
	campaign.id = "test"
	var saved: Dictionary = {"version": 7, "player": player.serialize(), "campaign": campaign.serialize()}
	saved.player.money = 321
	var before: Dictionary = saved.duplicate(true)
	var result: Dictionary = SaveUtils.prepare_import(saved, player, campaign, {}, {}, {})
	story.check(result.error.is_empty() and result.source_version == 7 and result.data == before,
		"Current import produces the explicitly expected profile without migration")
	result.data.player.money = 0
	story.check(saved == before and player.money == 0, "Import preparation changes neither input nor resource templates")
	saved.version = 6
	result = SaveUtils.prepare_import(saved, player, campaign, {}, {}, {})
	story.check(result.error.is_empty() and result.source_version == 6 and result.data.version == 7 and result.data.player.money == 321,
		"V6 import migrates once to V7 and preserves its wallet")
	saved.campaign.id = "other"
	result = SaveUtils.prepare_import(saved, player, campaign, {}, {}, {})
	story.check(result.error.contains("другой кампании") and result.data.is_empty(), "A save from a different campaign cannot replace this profile")
	saved.campaign.id = "test"
	saved.player.money = -1
	result = SaveUtils.prepare_import(saved, player, campaign, {}, {}, {})
	story.check(not result.error.is_empty(), "Negative imported money is rejected, not silently reset")
	saved.player.money = 1.5
	result = SaveUtils.prepare_import(saved, player, campaign, {}, {}, {})
	story.check(not result.error.is_empty(), "Fractional imported money is rejected, not silently truncated")
