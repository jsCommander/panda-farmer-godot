extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	var data: CampaignLevelData = StoryBattle.level([
		StoryBattle.wave([StoryBattle.enemy(5)]), StoryBattle.wave([StoryBattle.enemy(10)])])
	await story.start_battle(data)
	await story.answer(false)
	await story.answer()
	story.check(story.battle.session.wave_index == 1 and story.battle.session.waves_completed == 1, "Defeating the first wave advances to the second")
	story.check(story.battle.session.enemy_health[0] == 10 and story.battle.session.player_health == 4, "New wave brings fresh enemies but does not heal the player")
	story.check(story.result_dialog() == null, "Intermediate wave does not show a victory result")
	await story.capture("second-wave")
	await story.finish()
