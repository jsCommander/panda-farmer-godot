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
	await story.answer()
	story.check(story.battle.session.enemy_health[0] == 45, "Correct answer deals the player's five damage to the 50-HP enemy")
	story.check(story.battle.session.player_health == 5 and story.battle.session.correct_answers == 1, "A correct answer does not cause an enemy counterattack")
	story.check(not story.battle_ui.answers.buttons[0].disabled, "Answer controls unlock for the next question")
	await story.capture("after-correct-answer")
	await story.finish()
