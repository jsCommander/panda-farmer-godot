extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	# Given the first lesson is complete, select a different lesson from the map.
	PD.campaign.level_ratings["forest_nouns"] = 1
	story.refresh_player()
	await story.open_map()
	await story.select_level("forest_adjectives")
	story.check(story.map_ui.level_card.level_title.text == "Большие и маленькие", "Card describes the selected lesson")
	story.check(not story.map_ui.level_card.play_button.disabled, "Selected available lesson can be started")
	story.check(PD.selected_level_id == "forest_adjectives", "Selection is not silently replaced with the first level")
	await story.capture("selected-level")
	await story.finish()
