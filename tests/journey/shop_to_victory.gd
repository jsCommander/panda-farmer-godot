extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	PD.player.money = 100
	await story.open_map()
	await story.open_shop()
	await story.select_item("sword")
	await story.click(story.shop.get_node("%ItemAction") as Button)
	story.check(PD.player.money == 35 and PD.player.is_item_equipped("sword"), "Player buys and equips the sword before combat")
	await story.close_shop()
	await story.select_level("forest_nouns")
	await story.play_selected()
	story.check(story.battle.session.player_health == 6 and story.battle.session.hit_damage() == 6, "Purchased equipment affects the actual battle")
	await story.win_battle(true)
	story.check(story.battle.session.skills_triggered > 0, "Player charges and uses a skill while completing the authored level")
	story.check(story.result_dialog().stars.value == 3 and PD.player.money > 35, "Victory shows stars and credits the earned money")
	await story.capture("journey-victory")
	await story.return_to_map()
	await story.select_level("forest_adjectives")
	story.check(PD.player.is_item_equipped("sword") and not story.map_ui.level_card.play_button.disabled, "Player returns equipped and can continue to the next lesson")
	await story.capture("journey-next-level")
	await story.finish()
