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
	await story.win_battle()
	var result: BattleResultDialog = story.result_dialog()
	story.check(result != null and result.stars.value == 3, "Winning with correct answers displays three stars")
	story.check(PD.campaign.level_ratings.get("forest_nouns") == 3
		and PD.campaign.is_level_unlocked("forest_adjectives"), "Victory records the rating and opens the next lesson")
	var earned: int = PD.player.money
	story.check(earned == story.battle.session.reward.money + story.battle.session.enemy_money_earned
		and earned > 0 and story.battle.session.reward.claimed, "Wallet receives the base reward and enemy bounties once")
	await story.capture("victory-result")
	await story.return_to_map()
	await story.frames(12)
	story.check(PD.player.money == earned and story.marker("forest_nouns").rating.value == 3, "Returning to the map displays the result without paying it again")
	await story.select_level("forest_adjectives")
	story.check(not story.map_ui.level_card.play_button.disabled, "Next lesson is playable through its actual card")
	await story.capture("next-lesson-open")
	await story.finish()
