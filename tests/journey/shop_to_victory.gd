extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(5)], 60)
	# Three equipped hits leave 1 HP so the charged fireball finishes the second fight.
	story.prepare_single_wave("forest_adjectives", [StoryBattle.enemy(25)], 30)
	await story.open_map()
	await story.select_level("forest_nouns")
	await story.play_selected()
	story.check(story.battle.player_health == 5 and PD.player.equipment_slot("hand").item_id.is_empty()
		and PD.player.equipment_slot("head").item_id.is_empty(), "The first lesson starts with an unequipped panda")
	await story.answer()
	story.check(story.battle.waves_completed == 1 and story.result_dialog().stars.value == 3
		and PD.player.money == 63, "The unequipped panda wins one wave, earns 63 coins and unlocks the first weapon")
	story.check(PD.campaign.level_ratings["forest_nouns"] == 3
		and PD.campaign.is_content_unlocked(DR.items["rootbreaker"])
		and PD.campaign.is_content_unlocked(DR.skills["warrior_root_tap"])
		and not PD.campaign.owned_item_ids.has("rootbreaker")
		and not PD.campaign.owned_skill_ids.has("warrior_root_tap"),
		"Victory unlocks the lesson's item and skill for purchase, without free ownership")
	story.check(story.battle.reward.money == 60 and story.battle.enemy_money_earned == 3 and story.battle.reward.claimed,
		"The battle applies its base reward and bounty exactly once")
	await story.return_to_map()
	await story.frames(12)
	story.check(PD.player.money == 63 and story.marker("forest_nouns").rating.value == 3,
		"Returning to the map displays the result without paying it a second time")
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
	for answer: int in 3:
		await story.answer()
	story.check(story.battle.enemy_health[0] == 1 and not story.skill_card("attack").disabled,
		"The purchased weapon deals 24 damage in three answers and charges the real attack control")
	await story.use_skill("attack")
	story.check(story.battle.waves_completed == 1 and story.battle.turns == 3 and story.skill_activations == 1,
		"Three real answers charge the equipped skill, whose actual activation finishes the single wave")
	story.check(story.result_dialog().stars.value == 3 and PD.player.money == 41,
		"Victory credits the 35-coin skill-boosted reward and 3-coin bounty on top of the remaining 3 coins")
	await story.capture("journey-victory")
	await story.return_to_map()
	await story.select_level("forest_verbs")
	story.check(PD.player.is_item_equipped("rootbreaker") and not story.map_ui.level_card.play_button.disabled, "Player returns equipped and can continue to the next lesson")
	await story.capture("journey-next-level")
	await story.finish()
