extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	var player: PlayerData = preload("res://game_data/player/player.tres")
	var campaign: CampaignData = preload("res://game_data/campaign/main_campaign.tres")
	var saved: Dictionary = {"version": 6, "player": {"money": 123, "basic_attack_id": "basic_attack",
		"equipment_slots": [{"slot_id": "hand", "item_id": "sword"}]},
		"campaign": {"owned_item_ids": ["sword"], "level_ratings": {"meadow": 3, "forest_nouns": 1},
			"last_level_id": "numbers_subtraction", "encountered_enemy_ids": ["numbers_boss"]}}
	var before: Dictionary = saved.duplicate(true)
	var migrated: Dictionary = ProfileUtils.migrate_save(saved, player, campaign, {})
	story.check(migrated.version == 7 and migrated.player.money == 123
		and migrated.campaign.owned_item_ids == ["sword"], "V6 migration keeps money and purchases")
	story.check(migrated.campaign.level_ratings == {"forest_nouns": 3}
		and migrated.campaign.last_level_id == "necropolis_adjectives", "Renamed duplicate results retain the best rating and last location")
	story.check(ProfileUtils.slot_assignments(migrated.player.skill_slots, "skill_id").get("basic_attack") == "basic_attack"
		and migrated.campaign.encountered_enemy_ids == ["necropolis_boss"], "Migration preserves the ordinary attack and encountered boss")
	story.check(saved == before, "V6 migration does not mutate its input")
	await story.finish()
