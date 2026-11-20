extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await story.open_map()
	await story.select_level("forest_nouns")
	await story.play_selected()
	for answer: int in 5:
		await story.answer(false)
	story.check(story.battle.session.state == Constants.BattleState.DEFEAT and story.battle.session.player_health == 0, "Lethal counterattack ends the attempt in defeat")
	story.check(story.battle.session.reward.stars == 0 and PD.campaign.level_ratings.get("forest_nouns", 0) == 0
		and not PD.campaign.is_level_unlocked("forest_adjectives"), "Defeat does not mark the lesson complete or open the next lesson")
	await story.capture("defeat")
	var attempt: BattleSession = story.battle.session
	var result: BattleResultDialog = story.result_dialog()
	await story.click(result.retry_button)
	await story.battle_idle()
	story.check(story.battle.session != attempt and story.battle.session.player_health == 5, "Retry starts a new attempt at full initial health")
	story.check(story.battle.session.turns == 0 and story.battle.session.skills_triggered == 0
		and story.battle.session.pet == null and story.battle.session.charges == [0, 0, 0, 0], "Retry carries over no turns, charges, pet or applied skills")
	story.check(not get_tree().paused and story.result_dialog() == null, "Retry dismisses the result modal and unlocks play")
	await story.finish()
