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
	var card: BattleSkillCard = story.skill_card("attack")
	story.check(card.disabled, "A fresh attack card cannot be used before charging")
	await story.click(card)
	story.check(story.battle.session.skills_triggered == 0, "Clicking an uncharged skill does nothing")
	for answer: int in 4:
		await story.answer()
	story.check(not card.disabled and story.battle.session.skills_triggered == 0, "Four correct answers ready the skill without automatically casting it")
	await story.capture("charged-fireball")
	var question: LearningEntry = story.battle.session.entry
	await story.use_skill("attack")
	story.check(story.battle.session.enemy_health[0] == 28 and story.battle.session.enemy_burn_turns[0] == 2, "Fireball deals two damage and applies its burn")
	story.check(card.disabled and story.battle.session.charges[card.slot] == 0, "Using the skill spends its charge")
	story.check(story.battle.session.turns == 4 and story.battle.session.entry == question, "Skill use does not answer or replace the current question")
	await story.finish()
