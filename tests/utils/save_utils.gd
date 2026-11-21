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
	_check_v5_migration()
	_check_v6_migration()
	_check_v7_migration()
	_check_learning_history()
	_check_versions()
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
	var saved: Dictionary = {"version": 8, "player": {"money": 123, "equipment_slots": [
		{"slot_id": "hand", "item_id": "sword"}], "skill_slots": [{"slot_id": "attack", "skill_id": "lightning"}]},
		"campaign": {"id": "учёба", "owned_item_ids": ["sword"], "level_ratings": {"forest_nouns": 3}}}
	var original: Dictionary = saved.duplicate(true)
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
	story.check(migrated.version == 8 and migrated.player.money == 123, "Old save keeps its wallet in the current format")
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


func _check_v7_migration() -> void:
	var saved: Dictionary = {"version": 7, "player": {"money": 321, "equipment_slots": [
		{"slot_id": "hand", "item_id": "sword"}], "skill_slots": [{"slot_id": "attack", "skill_id": "lightning"}]},
		"campaign": {"owned_item_ids": ["sword"], "level_ratings": {"forest_nouns": 3}, "last_level_id": "forest_math"}}
	var before: Dictionary = saved.duplicate(true)
	var migrated: Dictionary = SaveMigration.migrate_save(saved, PlayerData.new(), CampaignData.new(), {})
	story.check(migrated.version == 8 and migrated.player.money == 321 and migrated.campaign == saved.campaign,
		"V7 keeps the wallet, campaign, purchases and location in V8")
	story.check(migrated.player.equipment_slots == saved.player.equipment_slots
		and migrated.player.skill_slots == saved.player.skill_slots
		and migrated.player.question_progress == {} and migrated.player.topic_last_practiced_at == {},
		"V7 keeps equipment and skills and starts learning without invented answers")
	story.check(saved == before, "V7 migration does not change its source")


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
		and SaveMigration.is_current_save({"version": 8.0, "player": {}, "campaign": {}}),
		"V5 through V8 remain readable, including version numbers parsed from JSON")
	for saved: Dictionary in [{}, {"version": 9}, {"version": "8"}, {"version": 6.5},
		{"version": INF}, {"version": 6, "player": []}, {"version": 7, "player": {}, "campaign": []}]:
		story.check(not SaveMigration.is_supported_save(saved)
			and SaveMigration.migrate_save(saved, PlayerData.new(), CampaignData.new(), {}).is_empty(),
			"Unsupported versions and malformed sections cannot be migrated: " + str(saved))
