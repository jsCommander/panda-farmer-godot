extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--restore-fixture="):
			await _restore_in_fresh_process(argument.trim_prefix("--restore-fixture="))
			return
	# A completed lesson is setup; this story proves that a real purchase survives a fresh process.
	PD.player.money = 100
	PD.campaign.level_ratings["forest_nouns"] = 3
	PD.campaign.last_level_id = "forest_adjectives"
	story.refresh_player()
	var path: String = story.save_fixture()
	await story.open_map()
	await story.open_shop()
	await story.select_item("rootbreaker")
	await story.click(story.shop.get_node("%ItemAction") as Button)
	await story.close_shop()
	SD.enabled = false
	var output: Array[String] = []
	var exit_code: int = OS.execute(OS.get_executable_path(), PackedStringArray([
		"--headless", "--quit-after", "6000", "--path", ProjectSettings.globalize_path("res://"),
		"res://tests/game/campaign/restore_progress.tscn", "--", "--test-profile", "--restore-fixture=" + path]), output, true)
	for line: String in output:
		print(line)
	story.check(exit_code == 0 and str(output).contains("PASS restore_progress"), "A separate Godot process loads and verifies the purchased equipment and progress")
	await story.finish()


func _restore_in_fresh_process(path: String) -> void:
	var allowed_directory: String = ProjectSettings.globalize_path("res://temp/ui-review/save-fixtures/")
	if not story.check(path.begins_with(allowed_directory) and path.get_file().begins_with("story_")
		and path.simplify_path() == path, "Child process only reads an explicitly isolated story fixture"):
		await story.finish()
		return
	SD.save_path = path
	SD.enabled = true
	var saved: Dictionary = SD.load_data()
	SD.enabled = false
	SD.save_path = SD.SAVE_PATH
	PD.restore(saved)
	await story.open_map()
	story.check(PD.player.money == 40 and PD.campaign.owned_item_ids.has("rootbreaker"), "Fresh process restores money and ownership from disk")
	story.check(PD.player.equipment_slot("hand").item_id == "rootbreaker" and PD.effective_stats.strength == 8, "Fresh process restores equipment and derives its stats")
	story.check(PD.campaign.level_ratings.get("forest_nouns") == 3
		and PD.campaign.last_level_id == "forest_adjectives", "Fresh process retains completion and last location")
	var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
	story.check(panda.rig.hand_item.texture == DR.items["rootbreaker"].texture, "Restored map renders the purchased weapon")
	await story.finish()
