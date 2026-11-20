extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	PD.player.skill_slot("support").skill = DR.skills["shield"]
	await story.start_battle(StoryBattle.training())
	for answer: int in 3:
		await story.answer(false)
	await story.use_skill("support")
	story.check(story.battle.session.shield == 2, "Charged support applies a two-point shield")
	await story.answer(false)
	story.check(story.battle.session.player_health == 2 and story.battle.session.shield == 1, "Shield spends one point instead of losing health to the next mistake")
	story.check(story.last_turn.absorbed_damage == 1, "Presented counterattack reports the absorbed hit")
	await story.finish()
