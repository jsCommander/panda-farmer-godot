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
	var lightning: SkillData = preload("res://game_data/skill/lightning.tres")
	var saved: Dictionary = {"version": 5, "coins": 123, "owned_cosmetics": ["sword"],
		"equipped_cosmetics": {"1": "sword"}, "owned_skills": ["lightning"],
		"skill_slots": ["lightning", "heal", "meteor"], "ordinary_attack": "basic_attack",
		"stars": {"meadow": 3}, "last_level": "pastures"}
	var before: Dictionary = saved.duplicate(true)
	var migrated: Dictionary = ProfileUtils.migrate_save(saved, player, campaign, {"lightning": lightning})
	story.check(migrated.version == 7 and migrated.player.money == 123, "Old save keeps its wallet in the current format")
	story.check(migrated.campaign.owned_item_ids == ["sword"] and migrated.campaign.owned_skill_ids == ["lightning"], "Migration keeps paid item and skill ownership")
	story.check(migrated.player.equipment_slots == [{"slot_id": "hand", "item_id": "sword"}]
		and ProfileUtils.slot_assignments(migrated.player.skill_slots, "skill_id").get("attack") == "lightning", "Migration keeps concrete equipment and skill assignments")
	story.check(migrated.campaign.level_ratings == {"forest_nouns": 3}
		and migrated.campaign.last_level_id == "robots_nouns", "Migration keeps completed lessons and renames the last location")
	story.check(saved == before, "Migration does not modify its parsed input")
	await story.finish()
