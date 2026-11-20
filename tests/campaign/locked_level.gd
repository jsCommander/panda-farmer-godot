extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await story.open_map()
	var before: Dictionary = PD.serialize()
	await story.select_level("forest_adjectives")
	story.check(story.map_ui.level_card.play_button.disabled, "Unfinished prerequisite keeps Play disabled")
	story.check(story.map_ui.level_card.unlock_label.is_visible_in_tree()
		and story.map_ui.level_card.unlock_label.text.contains("Лесная тропинка"), "Card explains which lesson to complete")
	await story.click(story.map_ui.level_card.play_button)
	story.check(get_tree().current_scene == story.map and PD.serialize() == before, "Clicking disabled Play cannot start combat or change progress")
	await story.capture("locked-level")
	await story.finish()
