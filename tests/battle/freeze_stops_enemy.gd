extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	PD.player.skill_slot("ultimate").skill = DR.skills["ice"]
	await story.start_battle(StoryBattle.training())
	for answer: int in 5:
		await story.answer()
	await story.use_skill("ultimate")
	story.check(story.battle.session.freeze_charges == 4, "Ultimate prepares four cancelled enemy actions")
	await story.answer(false)
	story.check(story.battle.session.player_health == 5 and story.battle.session.freeze_charges == 3, "Freeze cancels the next counterattack and spends one charge")
	story.check(story.last_turn.counter_frozen, "Actual presenter receives a frozen counterattack")
	await story.finish()
