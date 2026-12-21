extends Node

# --- @onready ---

@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var SD: GameSaveData = Services.require(Constants.SERVICE_SAVE_DATA) as GameSaveData
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var story: ScenarioFixture = %Fixture
@onready var tests: TestSuite = story.tests

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	var fixture_path: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--restore-fixture="):
			fixture_path = argument.trim_prefix("--restore-fixture=")
	await tests.describe("Progress persistence", func() -> void:
		if not fixture_path.is_empty():
			await tests.it("loads the purchased equipment in a fresh process", func() -> void:
				var fixture_path_argument: String = fixture_path
				var allowed_directory: String = ProjectSettings.globalize_path("res://temp/ui-review/save-fixtures/")
				if not tests.check(fixture_path_argument.begins_with(allowed_directory) and fixture_path_argument.get_file().begins_with("story_")
					and fixture_path_argument.simplify_path() == fixture_path_argument, "Child process only reads an explicitly isolated story fixture"):
					return
				SD.save_path = fixture_path_argument
				SD.enabled = true
				var saved: Dictionary = SD.load_data()
				SD.enabled = false
				SD.save_path = SD.SAVE_PATH
				PD.restore(saved)
				await story.open_map()
				tests.check(PD.player.money == 40 and PD.campaign.owned_item_ids.has("rootbreaker"), "Fresh process restores money and ownership from disk")
				tests.check(PD.player.equipment_slot("hand").item_id == "rootbreaker" and PD.effective_stats.strength == 8, "Fresh process restores equipment and derives its stats")
				tests.check(PD.campaign.level_ratings.get("forest_nouns") == Constants.LevelState.GOLD
					and PD.campaign.last_level_id == "forest_adjectives", "Fresh process retains completion and last location")
				var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
				tests.check(panda.rig.hand_item.texture == DR.item_by_id("rootbreaker").texture, "Restored map renders the purchased weapon")
			)

		else:
			await tests.it("restores recorded shop rewards without opening others from saved trophies", func() -> void:
				var saved: Dictionary = PD.serialize()
				saved.player.money = 10000
				saved.campaign.level_ratings = {"forest_nouns": Constants.LevelState.GOLD}
				saved.campaign.unlocked_item_ids = ["shepherd_hood"]
				PD.restore(saved)
				await story.open_map()
				await story.open_shop()
				await story.select_item("rootbreaker")
				tests.check(not story.shop.item_action.visible,
					"A trophy with no recorded reward does not make the reward purchasable after restore")
				await story.select_item("shepherd_hood")
				tests.check(story.shop.item_action.visible and not story.shop.item_action.disabled,
					"A recorded reward remains purchasable independently of the saved level rating")
			)

			await tests.it("removes retired rewards while keeping current purchases from an existing collection", func() -> void:
				var saved: Dictionary = PD.serialize()
				var collection: Array[String] = ["warrior_strike", "mage_fireball", "common_heal", "common_frozen_time",
					"abyss_shell", "mage_arcane_shield", "mage_meteor_shower", "warrior_root_tap"]
				saved.player.money = 1234
				saved.player.skill_slots = [{"slot_id": "basic_attack", "skill_id": "warrior_root_tap"},
					{"slot_id": "attack", "skill_id": "mage_fireball"}, {"slot_id": "support", "skill_id": "abyss_shell"},
					{"slot_id": "ultimate", "skill_id": "mage_meteor_shower"}, {"slot_id": "tactic", "skill_id": ""}]
				saved.campaign.owned_skill_ids = collection.duplicate()
				saved.campaign.unlocked_skill_ids = collection.duplicate()
				saved.campaign.level_ratings = {"forest_adjectives": Constants.LevelState.GOLD}
				story.save_fixture()
				tests.check(SD.save_data(saved) == OK, "The old collection is written only to a new isolated fixture")
				var restored: Dictionary = SD.load_data()
				SD.enabled = false
				PD.restore(restored)
				var expected_collection: Array[String] = collection.duplicate()
				for id: String in ["mage_arcane_shield", "mage_meteor_shower", "warrior_root_tap"]:
					expected_collection.erase(id)
				expected_collection.append("warrior_power_strike")
				expected_collection.append("warrior_sweeping_strike")
				tests.check(PD.campaign.owned_skill_ids == expected_collection and PD.player.money == 1234
					and PD.player.skill_slot("basic_attack").skill == null
					and PD.player.skill_slot("attack").skill == DR.skill_by_id("mage_fireball")
					and PD.player.skill_slot("support").skill == DR.skill_by_id("abyss_shell")
					and PD.player.skill_slot("ultimate").skill == null
					and PD.player.skill_slot("tactic").skill == null
					and PD.campaign.level_ratings["forest_adjectives"] == Constants.LevelState.GOLD,
					"Removed rewards leave empty assignments while surviving purchases, coins and gold remain; available starters do not refill explicit empty slots")
				await story.open_map()
				var loadout: SkillLoadout = await story.open_skill_shop("support")
				tests.check(not loadout.skill_catalog.has_entry("mage_arcane_shield"), "The deleted support card is absent even from an old paid collection")
				await story.select_skill(loadout, DR.skill_by_id("abyss_shell").display_name)
				await story.capture("support-shop-abyss-pressure")
				await story.select_skill(loadout, DR.skill_by_id("common_frozen_time").display_name)
				await story.apply_skill(loadout)
				tests.check(PD.player.skill_slot("support").skill == DR.skill_by_id("common_frozen_time")
					and PD.player.money == 1234 and PD.campaign.owned_skill_ids == expected_collection,
					"A surviving purchased support can still be assigned without repurchase")
				await story.close_shop()
			)

			await tests.it("preserves a real purchase after restarting the game", func() -> void:
				# A completed lesson is setup; this story proves that a real purchase survives a fresh process.
				story.prepare_profile(160, {"forest_nouns": Constants.LevelState.GOLD})
				PD.campaign.last_level_id = "forest_adjectives"
				var path: String = story.save_fixture()
				await story.open_map()
				await story.buy_item("rootbreaker")
				SD.enabled = false
				var output: Array[String] = []
				var exit_code: int = OS.execute(OS.get_executable_path(), PackedStringArray([
					"--headless", "--quit-after", "6000", "--path", ProjectSettings.globalize_path("res://"),
					"res://tests/game/campaign/restore_progress.tscn", "--", "--test-profile", "--restore-fixture=" + path]), output, true)
				for line: String in output:
					print(line)
				tests.check(exit_code == 0 and str(output).contains("PASS restore_progress"), "A separate Godot process loads and verifies the purchased equipment and progress")
			)

	)
	await tests.finish()
