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
	story.check(story.battle.session.pet != null and story.battle.session.pet.actor.health == 3, "Summon creates the first pet form with its own health")
	var visual: BattlePet = story.battle.get_node("%Pet") as BattlePet
	story.check(visual.visible, "Summoned pet is actually displayed on the battlefield")
	await story.capture("summoned-pet")
	await story.answer()
	story.check(story.last_turn.pet_damage == 2 and story.battle.session.enemy_health[0] == 23, "Next correct answer deals five player damage plus two pet damage")
	await story.finish()
