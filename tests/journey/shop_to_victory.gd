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
	story.check(story.battle.player_health == 5 and PD.player.equipment_slot("hand").item_id.is_empty()
		and PD.player.equipment_slot("head").item_id.is_empty(), "The first lesson starts with an unequipped panda")
	await story.win_battle(true)
	story.check(story.result_dialog().stars.value == 3, "The unequipped panda earns the first weapon's unlock through real answers")
	await story.return_to_map()
	var money: int = PD.player.money
	await story.open_shop()
	await story.select_item("rootbreaker")
	await story.click(story.shop.get_node("%ItemAction") as Button)
	story.check(PD.player.money == money - 60 and PD.player.is_item_equipped("rootbreaker"),
		"The player spends earned coins on the newly unlocked warrior weapon")
	await story.close_shop()
	await story.select_level("forest_adjectives")
	await story.play_selected()
	story.check(story.battle.player_health == 5 and story.battle.hit_damage() == 8, "Purchased equipment affects the next actual battle")
	await story.win_battle(true)
	story.check(story.skill_activations > 0, "Player charges and uses a skill while completing the authored level")
	story.check(story.result_dialog().stars.value == 3 and PD.player.money > money - 60, "Victory shows stars and credits the earned money")
	await story.capture("journey-victory")
	await story.return_to_map()
	await story.select_level("forest_verbs")
	story.check(PD.player.is_item_equipped("rootbreaker") and not story.map_ui.level_card.play_button.disabled, "Player returns equipped and can continue to the next lesson")
	await story.capture("journey-next-level")
	await story.finish()
