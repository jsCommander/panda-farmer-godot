extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	PD.campaign.level_ratings["forest_nouns"] = 1
	story.refresh_player()
	await story.open_map()
	await story.select_level("forest_adjectives")
	await story.play_selected()
	story.check(story.battle.level_id == "forest_adjectives", "Play starts the selected lesson rather than the default lesson")
	story.check(story.battle_ui.prompt_label.text == story.battle.session.entry.prompt
		and not story.battle_ui.prompt_label.text.is_empty(), "Battle presents its actual learning question")
	story.check(story.battle.session.player_health == 5 and story.battle.session.hit_damage() == 5, "Battle starts with the prepared player's stats")
	story.check(story.battle_ui.answers.buttons.size() == 3 and not story.battle_ui.answers.buttons[0].disabled, "Player can answer using the three visible controls")
	await story.capture("selected-battle")
	await story.finish()
