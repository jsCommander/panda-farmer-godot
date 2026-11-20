extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await story.start_battle(StoryBattle.training())
	await story.answer(false)
	story.check(story.battle.session.player_health == 4, "Enemy answers a mistake with one damage")
	story.check(story.battle.session.enemy_health[0] == 50 and story.battle.session.correct_answers == 0, "An incorrect answer does not hurt the enemy or count as correct")
	story.check(not story.battle_ui.answers.buttons[0].disabled, "Player can continue answering after the counterattack")
	await story.finish()
