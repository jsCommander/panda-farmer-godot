extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await story.start_battle(DR.level_by_id("forest_boss"))
	story.check(story.battle.session.alive_count() == 3, "Authored boss summons two independent helpers")
	var acorn: int = story.enemy_slot("forest_acorn")
	var sprout: int = story.enemy_slot("forest_sprout_round")
	var boss: int = story.enemy_slot("forest_boss")
	if not story.check(acorn >= 0 and sprout >= 0 and boss >= 0, "Summoned helpers are the boss's actual content"):
		await story.finish()
		return
	var helper: BattleFighter = story.battle.get_node("%%Enemy%d" % (acorn + 1)) as BattleFighter
	story.check(helper.visible, "Helper appears through the real summoning presentation")
	await story.capture("boss-with-helpers")
	var before: int = story.battle.session.enemy_health[acorn]
	story.check(story.battle.session.target_slot() == acorn, "Summoned helper is a normal attack target")
	await story.answer()
	story.check(story.battle.session.enemy_health[acorn] < before
		and story.battle.session.enemy_health[boss] == 14, "Player damages the helper independently of the summoner")
	await story.finish()
