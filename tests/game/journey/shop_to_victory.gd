extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture
@onready var tests: TestSuite = story.tests

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await tests.describe("Reward to purchase", func() -> void:
		await tests.it("spends earned coins on a weapon that strengthens the next battle", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(5)], 120)
			story.prepare_single_wave("forest_adjectives", [StoryBattle.enemy(24)], 30)
			await story.open_map()
			await story.play_level("forest_nouns")
			tests.check(story.battle.player_health == 5 and PD.player.equipment_slot("hand").item_id.is_empty()
				and PD.player.equipment_slot("head").item_id.is_empty(), "The first lesson starts with an unequipped panda")
			await story.answer()
			tests.check(story.battle.waves_completed == 1 and story.result_dialog().achievement.value == Constants.LevelState.GOLD
				and PD.player.money == 121, "The unequipped panda wins one wave, earns 121 coins and unlocks the first weapon")
			tests.check(PD.campaign.level_ratings["forest_nouns"] == Constants.LevelState.GOLD
				and PD.campaign.is_content_unlocked(DR.items["rootbreaker"])
				and not PD.campaign.is_content_unlocked(DR.skills["warrior_root_tap"])
				and not PD.campaign.owned_item_ids.has("rootbreaker")
				and not PD.campaign.owned_skill_ids.has("warrior_root_tap"),
				"Gold unlocks only the lesson's weapon for purchase, without free ownership or an extra skill")
			tests.check(story.battle.reward.money == 120 and story.battle.enemy_money_earned == 1 and story.battle.reward.claimed,
				"The battle applies its base reward and bounty exactly once")
			await story.return_to_map()
			await story.frames(12)
			tests.check(PD.player.money == 121 and story.marker("forest_nouns").state == Constants.LevelState.GOLD,
				"Returning to the map displays the result without paying it a second time")
			var money: int = PD.player.money
			await story.open_shop()
			await story.select_item("rootbreaker")
			await story.click(story.shop.item_action)
			tests.check(PD.player.money == money - 120 and PD.player.is_item_equipped("rootbreaker"),
				"The player spends earned coins on the newly unlocked warrior weapon")
			await story.close_shop()
			await story.play_level("forest_adjectives")
			tests.check(story.battle.player_health == 5 and story.battle.hit_damage() == 8, "Purchased equipment affects the next actual battle")
			for answer: int in 3:
				await story.answer()
			tests.check(story.battle.enemy_health[0] == 0
				and not story.skill_card("attack").is_visible_in_tree()
				and story.battle_ui.skill_hand.cards.filter(func(card: BattleSkillCard) -> bool: return card.is_visible_in_tree()).size() == 1
				and story.skill_card("ultimate").skill_icon.texture == DR.skills["warrior_sweeping_strike"].icon_texture,
				"The purchased weapon deals 24 damage in three answers without offering an unearned charged attack")
			tests.check(story.battle.waves_completed == 1 and story.battle.turns == 3 and story.skill_activations == 0,
				"Three real ordinary attacks finish the single wave without using the available starter ultimate")
			tests.check(story.result_dialog().achievement.value == Constants.LevelState.GOLD and PD.player.money == 32,
				"Victory credits the 30-coin reward and 1-coin bounty on top of the remaining 1 coin without an unused skill bonus")
			await story.capture("journey-victory")
			await story.return_to_map()
			await story.select_level("forest_verbs")
			tests.check(PD.player.is_item_equipped("rootbreaker") and not story.map_ui.level_card.play_button.disabled, "Player returns equipped and can continue to the next lesson")
			await story.capture("journey-next-level")
		)

	)
	await tests.finish()
