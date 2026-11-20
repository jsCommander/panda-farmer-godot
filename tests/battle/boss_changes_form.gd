extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	# Small independent copies isolate form transitions from helper summons.
	var boss: EnemyData = DR.enemies["forest_boss"].duplicate() as EnemyData
	var second: EnemyData = DR.enemies["forest_phase_2"].duplicate() as EnemyData
	var third: EnemyData = DR.enemies["forest_phase_3"].duplicate() as EnemyData
	for form: EnemyData in [boss, second, third]:
		form.max_health = 5
		form.defense = 0
		form.strength = 1
		form.skills = [DR.skills["basic_attack"]]
		form.summons = []
	boss.phases = [second, third]
	await story.start_battle(StoryBattle.level([StoryBattle.wave([boss])]))
	var slot: int = story.enemy_slot("forest_boss")
	if not story.check(slot >= 0, "Boss is present in the battle"):
		await story.finish()
		return
	await story.answer(false)
	await story.answer()
	var current: EnemyData = story.battle.session.enemy_data(slot)
	story.check(current != null and current.id == "forest_phase_2"
		and story.battle.session.player_health == 4, "First defeat displays the second form without healing the player")
	story.check(story.battle.session.enemy_money_earned == 0 and story.result_dialog() == null, "Intermediate form gives neither final bounty nor victory")
	await story.capture("boss-second-form")
	await story.answer()
	current = story.battle.session.enemy_data(slot)
	story.check(current != null and current.id == "forest_phase_3"
		and story.battle.session.player_health == 4, "Second defeat displays the last form without healing")
	await story.answer()
	story.check(story.battle.session.state == Constants.BattleState.VICTORY and story.result_dialog() != null, "Only defeating the final form completes the battle")
	story.check(story.battle.session.enemy_money_earned == boss.money_reward, "All three forms give the source enemy's bounty exactly once")
	await story.finish()
