extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	PD.player.skill_slot("attack").skill = DR.skills["basic_summon"]
	await story.start_battle(StoryBattle.training())
	for answer: int in 4:
		await story.answer()
	await story.use_skill("attack")
	await story.answer(false)
	story.check(story.battle.session.pet.actor.health == 2 and story.battle.session.player_health == 5, "Living pet takes the enemy counterattack instead of the player")
	story.check(story.last_turn.counter_targets_pet and story.last_turn.pet_damage_taken == 1, "Presented action identifies the pet as the victim")
	await story.finish()
