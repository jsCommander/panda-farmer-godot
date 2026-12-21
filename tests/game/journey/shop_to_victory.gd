extends Node

# --- @onready ---

@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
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
			var first_enemy: EnemyData = StoryBattle.enemy(10)
			first_enemy.money_reward = 121
			var next_enemy: EnemyData = StoryBattle.enemy(24)
			next_enemy.money_reward = 31
			story.prepare_single_wave("forest_nouns", [first_enemy])
			story.prepare_single_wave("forest_adjectives", [next_enemy])
			await story.open_map()
			await story.play_level("forest_nouns")
			await story.answer()
			tests.check(story.battle.enemy_health[0] == 5 and PD.player.money == 0
				and story.battle.enemy_money_earned == 0,
				"A correct answer and nonlethal damage do not pay coins")
			await story.answer()
			tests.check(PD.player.money == 121 and story.battle.enemy_money_earned == 121
				and story.battle.enemy_money_claimed == 121
				and story.battle.reward.claimed,
				"Defeating the enemy pays exactly its 121-coin fixture bounty, without a completion bonus")
			tests.check(PD.campaign.is_content_unlocked(DR.item_by_id("rootbreaker"))
				and not PD.campaign.owned_item_ids.has("rootbreaker"),
				"The victory opens the weapon for purchase without granting ownership")
			var duplicate_payment: int = PD.claim_enemy_money(story.battle, "forest_nouns")
			tests.check(duplicate_payment == 0 and PD.player.money == 121,
				"Requesting the same enemy bounty again cannot pay twice")
			await story.return_to_map()
			tests.check(PD.player.money == 121, "Returning to the map does not pay the bounty again")
			await story.open_shop()
			await story.select_item("rootbreaker")
			await story.click(story.shop.item_action)
			tests.check(PD.player.money == 1 and PD.campaign.owned_item_ids.count("rootbreaker") == 1
				and PD.player.is_item_equipped("rootbreaker"),
				"Buying the 120-coin weapon spends earned coins, grants ownership once and equips it")
			await story.capture("earned-coins-purchase")
			await story.close_shop()
			await story.play_level("forest_adjectives")
			tests.check(story.battle.hit_damage() == 8 and PD.player.money == 1,
				"The next battle uses the purchased weapon and the remaining wallet")
			for answer: int in 3:
				await story.answer()
			tests.check(story.battle.enemy_health[0] == 0 and PD.player.money == 32
				and story.battle.enemy_money_earned == 31 and story.battle.enemy_money_claimed == 31,
				"The next defeated enemy adds only its 31-coin fixture bounty to the remaining coin")
			await story.capture("journey-victory")
			await story.return_to_map()
			tests.check(PD.player.is_item_equipped("rootbreaker") and PD.player.money == 32,
				"The purchase and wallet survive scene changes without another payout")
		)

	)
	await tests.finish()
