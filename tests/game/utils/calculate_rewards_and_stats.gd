extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture
@onready var tests: TestSuite = story.tests

# --- State ---

var _budget: SkillBudget = SkillBudget.new()

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await tests.describe("Combat calculations", func() -> void:
		await tests.it("adds all five bonuses from either equipment slot without mutating content", func() -> void:
			var player: PlayerData = PlayerData.new()
			player.max_health = 20
			player.strength = 5
			player.magic = 5
			player.physical_defense = 1
			player.magic_defense = 2
			var hand: EquipmentSlotData = EquipmentSlotData.new()
			hand.kind = Constants.EquipmentSlotKind.HAND
			hand.item_id = "club"
			var head: EquipmentSlotData = EquipmentSlotData.new()
			head.kind = Constants.EquipmentSlotKind.HEAD
			head.item_id = "cap"
			player.equipment_slots = [hand, head]
			var club: ItemData = ItemData.new()
			club.slot = Constants.EquipmentSlotKind.HAND
			club.health_bonus = 7
			club.strength_bonus = 2
			club.magic_bonus = 3
			club.physical_defense_bonus = 4
			club.magic_defense_bonus = 1
			var cap: ItemData = club.duplicate() as ItemData
			cap.slot = Constants.EquipmentSlotKind.HEAD
			var items: Dictionary[String, ItemData] = {"club": club, "cap": cap}
			var equipped: CharacterData = CampaignBalance.effective_stats(player, items)
			tests.check(equipped.max_health == 34 and equipped.strength == 9 and equipped.magic == 11
				and equipped.physical_defense == 9 and equipped.magic_defense == 4,
				"Both slots add HP, strength, intellect and their independent defenses without slot-specific stat restrictions")
			hand.item_id = ""
			var head_only: CharacterData = CampaignBalance.effective_stats(player, items)
			tests.check(head_only.max_health == 27 and head_only.strength == 7 and head_only.magic == 8
				and head_only.physical_defense == 5 and head_only.magic_defense == 3,
				"Removing the weapon removes its HP and defenses but retains all five headwear bonuses")
			head.item_id = ""
			var unequipped: CharacterData = CampaignBalance.effective_stats(player, items)
			tests.check(unequipped.max_health == 20 and unequipped.strength == 5 and unequipped.magic == 5
				and unequipped.physical_defense == 1 and unequipped.magic_defense == 2,
				"Removing the headwear also removes its attack stats and restores every base value")
			tests.check(player.max_health == 20 and player.strength == 5 and player.magic == 5
				and player.physical_defense == 1 and player.magic_defense == 2
				and club.health_bonus == 7 and club.strength_bonus == 2 and club.magic_bonus == 3
				and club.physical_defense_bonus == 4 and club.magic_defense_bonus == 1
				and cap.health_bonus == 7 and cap.strength_bonus == 2 and cap.magic_bonus == 3
				and cap.physical_defense_bonus == 4 and cap.magic_defense_bonus == 1,
				"Equipping and removing either item never rewrites the player or shared item bonuses")
		)

		await tests.it("subtracts the recipient's defense from damage", func() -> void:
			var hit: SkillEffectData = SkillEffectData.new()
			hit.kind = SkillEffectData.Kind.DAMAGE
			hit.magnitude = 8.0
			var skill: SkillData = SkillData.new()
			skill.effects = [hit]
			var target: BattleCombatantState = StoryBattle.actor(20, 1, 3)
			var result: SkillEffectResult = BattleBalance.apply(skill, StoryBattle.actor(20, 1), [target], 0, 1)
			tests.check(result.damage == [5] and result.opponents[0].health == 15, "Three physical defense subtracts three HP from an eight-HP physical hit")
			tests.check(target.health == 20 and target.data.physical_defense == 3, "Pure calculation does not mutate live health or permanent defense")
			var magical_target: CharacterData = target.data.duplicate() as CharacterData
			magical_target.magic_defense = 1
			target.configure(magical_target, [20], 0)
			hit.damage_type = SkillEffectData.DamageType.MAGICAL
			result = BattleBalance.apply(skill, StoryBattle.actor(20, 1), [target], 0, 1)
			tests.check(result.damage == [7], "A magical hit subtracts only the matching magic defense")
			hit.damage_type = SkillEffectData.DamageType.PHYSICAL
			hit.magnitude = 1.0
			result = BattleBalance.apply(skill, StoryBattle.actor(20, 1), [target], 0, 1)
			tests.check(result.damage == [1], "Defense above a positive hit leaves the one-HP damage floor")
		)

		await tests.it("rounds each damage and healing result to whole HP", func() -> void:
			var caster: BattleCombatantState = StoryBattle.actor(20, 1)
			var target: BattleCombatantState = StoryBattle.actor(20, 1)
			var hit: SkillEffectData = SkillEffectData.new()
			var skill: SkillData = SkillData.new()
			skill.effects = [hit]
			var magnitudes: Array[float] = [0.1, 1.4, 1.5, 1.6]
			var damages: Array[int] = [1, 1, 2, 2]
			for index: int in magnitudes.size():
				hit.magnitude = magnitudes[index]
				var result: SkillEffectResult = BattleBalance.apply(skill, caster, [target], 0, 1)
				tests.check(result.damage == [damages[index]] and result.opponents[0].health == 20 - damages[index],
					"Positive damage rounds to the nearest whole HP with a minimum of one: " + str(magnitudes[index]))
			var stats: CharacterData = CharacterData.new()
			stats.max_health = 20
			stats.magic = 0
			caster.configure(stats, [20], 0)
			hit.damage_type = SkillEffectData.DamageType.MAGICAL
			var zero: SkillEffectResult = BattleBalance.apply(skill, caster, [target], 0, 1)
			tests.check(zero.damage == [0] and zero.opponents[0].health == 20,
				"Zero source power stays zero damage rather than becoming a minimum one-HP hit")
			var heal: SkillEffectData = SkillEffectData.new()
			heal.kind = SkillEffectData.Kind.HEAL
			heal.target = SkillEffectData.Target.SELF
			skill.effects = [heal]
			var patient: BattleCombatantState = StoryBattle.actor(7, 1)
			patient.health = 1
			var fractions: Array[float] = [0.1, 0.2, 0.3]
			var healing: Array[int] = [1, 1, 2]
			for index: int in fractions.size():
				heal.magnitude = fractions[index]
				var result: SkillEffectResult = BattleBalance.apply(skill, patient, [], -1, 1)
				tests.check(result.healing == healing[index] and result.caster.health == 1 + healing[index],
					"Percentage healing rounds its own result to whole HP without a stored remainder: " + str(fractions[index]))
			patient = StoryBattle.actor(3, 1)
			patient.health = 1
			heal.magnitude = 0.1
			var small: SkillEffectResult = BattleBalance.apply(skill, patient, [], -1, 1)
			tests.check(small.healing == 1 and small.caster.health == 2,
				"A positive heal below half an HP still restores one HP immediately")
			patient.health = 2
			heal.magnitude = 1.0
			var capped: SkillEffectResult = BattleBalance.apply(skill, patient, [], -1, 1)
			tests.check(capped.healing == 1 and capped.caster.health == 3,
				"Whole-HP healing never raises the recipient above maximum health")
			var full: SkillEffectResult = BattleBalance.apply(skill, capped.caster, [], -1, 1)
			tests.check(full.healing == 0 and full.caster.health == 3,
				"Healing a full-health actor restores zero instead of an artificial minimum HP")
		)

		await tests.it("applies shields after defense", func() -> void:
			var target: BattleCombatantState = StoryBattle.actor(20, 1, 3)
			var shield: SkillEffectData = SkillEffectData.new()
			shield.kind = SkillEffectData.Kind.SHIELD
			target.gain_shield(shield, 1, 0)
			var hit: SkillEffectData = SkillEffectData.new()
			hit.kind = SkillEffectData.Kind.DAMAGE
			hit.magnitude = 80.0
			var skill: SkillData = SkillData.new()
			skill.effects = [hit]
			var result: SkillEffectResult = BattleBalance.apply(skill, StoryBattle.actor(20, 1), [target], 0, 1)
			tests.check(result.damage == [0] and result.opponents[0].health == 20, "One shield blocks an arbitrarily powerful physical attack completely")
			tests.check(result.opponents[0].shield_amount() == 0 and result.opponents[0].data.physical_defense == 3, "Shield is spent, permanent defense is not")
			tests.check(target.health == 20 and target.shield_amount() == 1, "Live inputs remain unchanged until their owner applies the result")
		)

	)
	await tests.describe("Reward calculations", func() -> void:
		await tests.it("keeps gold after a worse replay and improves ordinary completion", func() -> void:
			tests.check(CampaignBalance.best_rating(Constants.LevelState.GOLD, Constants.LevelState.COMPLETED)
				== Constants.LevelState.GOLD, "An ordinary replay cannot remove an earned gold trophy")
			tests.check(CampaignBalance.best_rating(Constants.LevelState.COMPLETED, Constants.LevelState.GOLD)
				== Constants.LevelState.GOLD, "A better replay improves the stored result")
		)

		await tests.it("resolves four level states and queues each new island once", func() -> void:
			var lesson: CampaignLevelData = CampaignLevelData.new()
			lesson.id = "lesson"
			var boss: CampaignLevelData = CampaignLevelData.new()
			boss.id = "boss"
			boss.is_boss = true
			var next_lesson: CampaignLevelData = CampaignLevelData.new()
			next_lesson.id = "next_lesson"
			var first: ZoneData = ZoneData.new()
			first.id = "first"
			first.levels = [lesson, boss]
			var next: ZoneData = ZoneData.new()
			next.id = "next"
			next.levels = [next_lesson]
			var campaign: CampaignData = CampaignData.new()
			campaign.zones = [first, next]
			tests.check(campaign.level_state("lesson") == Constants.LevelState.UNLOCKED
				and campaign.level_state("boss") == Constants.LevelState.LOCKED
				and campaign.level_state("next_lesson") == Constants.LevelState.LOCKED
				and campaign.level_state("unknown") == Constants.LevelState.LOCKED,
				"A fresh campaign exposes one unlocked lesson and locked prerequisites through the same state enum")
			campaign.record_level_result("lesson", Constants.LevelState.COMPLETED)
			tests.check(campaign.pending_zone_reveal_ids.is_empty()
				and campaign.level_state("lesson") == Constants.LevelState.COMPLETED
				and campaign.level_state("boss") == Constants.LevelState.UNLOCKED
				and campaign.level_state("next_lesson") == Constants.LevelState.LOCKED,
				"Ordinary completion opens the next lesson without opening the next island")
			campaign.record_level_result("boss", Constants.LevelState.GOLD)
			tests.check(campaign.pending_zone_reveal_ids == ["next"] and campaign.last_level_id == "boss"
				and campaign.level_state("boss") == Constants.LevelState.GOLD
				and campaign.level_state("next_lesson") == Constants.LevelState.UNLOCKED,
				"Finishing the last prerequisite queues exactly the newly unlocked island")
			campaign.record_level_result("boss", Constants.LevelState.COMPLETED)
			tests.check(campaign.pending_zone_reveal_ids == ["next"] and campaign.level_ratings["boss"] == Constants.LevelState.GOLD,
				"A replay neither duplicates a pending island appearance nor lowers its prerequisite rating")
			campaign.record_level_result("boss", Constants.LevelState.UNLOCKED)
			tests.check(campaign.level_state("boss") == Constants.LevelState.GOLD
				and campaign.completed_levels(first) == 2,
				"A failed replay cannot remove gold or count an unlocked lesson as an additional completion")
			campaign.pending_zone_reveal_ids.clear()
			campaign.record_level_result("boss", Constants.LevelState.GOLD)
			tests.check(campaign.pending_zone_reveal_ids.is_empty(), "A replay cannot requeue an already revealed island")
		)

		await tests.it("awards gold at ninety percent only on victory without a coin premium", func() -> void:
			var reward: BattleReward = BattleBalance.reward(Constants.BattleOutcome.VICTORY, 10, 9, 100, 7, 2, 100, 100)
			tests.check(reward.rating == Constants.LevelState.GOLD and reward.money == 108 and reward.enemy_money == 7,
				"Exactly ninety percent earns a trophy without a separate coin premium")
			reward = BattleBalance.reward(Constants.BattleOutcome.VICTORY, 100, 89, 100, 0, 0, 100, 100)
			tests.check(reward.rating == Constants.LevelState.COMPLETED, "Eighty-nine percent completes a level without a trophy")
			reward = BattleBalance.reward(Constants.BattleOutcome.VICTORY, 10, 7, 100, 0, 0, 100, 100)
			tests.check(reward.rating == Constants.LevelState.COMPLETED and reward.money == 63, "Seventy percent gives ordinary completion and the unchanged mistake penalty")
			reward = BattleBalance.reward(Constants.BattleOutcome.VICTORY, 10, 6, 100, 0, 0, 100, 100)
			tests.check(reward.rating == Constants.LevelState.COMPLETED and reward.money == 56, "A victory below seventy percent still completes the level")
			reward = BattleBalance.reward(Constants.BattleOutcome.VICTORY, 0, 0, 100, 0, 0, 100, 100)
			tests.check(reward.rating == Constants.LevelState.COMPLETED, "A victory with no answers cannot manufacture a gold trophy")
			reward = BattleBalance.reward(Constants.BattleOutcome.VICTORY, 10, 10, 100, 0, 10, 100, 100)
			tests.check(reward.money == 160 and is_equal_approx(reward.combo_multiplier, 1.6),
				"Offensive skill bonuses retain their 1.6 cap")
			reward = BattleBalance.reward(Constants.BattleOutcome.DEFEAT, 10, 3, 100, 7, 2, 25, 100)
			tests.check(reward.rating == Constants.LevelState.UNLOCKED and reward.money == 5 and reward.enemy_money == 7,
				"Defeat retains proportional money and bounties without completion or a trophy")
			reward = BattleBalance.reward(Constants.BattleOutcome.DEFEAT, 10, 10, 100, 0, 0, 25, 100)
			tests.check(reward.rating == Constants.LevelState.UNLOCKED, "Even perfect accuracy cannot award a trophy for a defeat")
			reward = BattleBalance.reward(Constants.BattleOutcome.ACTIVE, 10, 10, 100, 7, 2, 100, 100)
			tests.check(reward.rating == Constants.LevelState.UNLOCKED and reward.money == 0 and reward.enemy_money == 0,
				"An active battle cannot produce a reward")
		)

		await tests.it("distinguishes locked rewards from unbought and owned rewards", func() -> void:
			tests.check(ProgressionUtils.percent(0.9) == "90" and ProgressionUtils.percent(0.955) == "95,5"
				and ProgressionUtils.percent(1.0) == "100",
				"Accuracy and requirement text preserve fractional percentages without a redundant decimal")
			tests.check(ProgressionUtils.reward_availability(60, false, false)
				== "За золото: победа и не менее 90% верных ответов",
				"A closed reward states the victory and gold condition once")
			tests.check(ProgressionUtils.reward_availability(60, true, false) == "В магазине · 60 монет",
				"An unlocked reward names its normal purchase price instead of implying free ownership")
			tests.check(ProgressionUtils.reward_availability(0, true, false) == "В магазине · бесплатно",
				"A free opening still directs the player to obtain it in the shop")
			tests.check(ProgressionUtils.reward_availability(60, true, true) == "Уже куплено",
				"An owned reward does not ask the player to pay a second time")
		)

	)
	await tests.describe("Equipment budgets", func() -> void:
		await tests.it("charges each of the five stats its own price in either slot", func() -> void:
			var budget: ItemBudget = ItemBudget.new()
			var stats: Array[String] = ["health_bonus", "strength_bonus", "physical_defense_bonus", "magic_defense_bonus", "magic_bonus"]
			var prices: Array[int] = [8, 40, 16, 16, 40]
			var item: ItemData = ItemData.new()
			for slot: Constants.EquipmentSlotKind in [Constants.EquipmentSlotKind.HAND, Constants.EquipmentSlotKind.HEAD]:
				item.slot = slot
				for index: int in stats.size():
					item.set(stats[index], 1)
					tests.check(item.price == prices[index] and budget.cost(item) == prices[index],
						"One point of %s determines its computed price in either slot: %d" % [stats[index], prices[index]])
					item.set(stats[index], 0)
			item.health_bonus = 1
			item.strength_bonus = 3
			item.magic_bonus = 1
			item.physical_defense_bonus = 1
			item.magic_defense_bonus = 1
			tests.check(budget.cost(item) == 200 and budget.validate_item(item).is_empty(),
				"Mixed bonuses pay 8 + 120 + 40 + 16 + 16 and exactly fit the common budget")
			item.physical_defense_bonus = 2
			item.magic_defense_bonus = 0
			tests.check(budget.cost(item) == 200 and budget.validate_item(item).is_empty(),
				"The two defenses can differ and each spends only its own priced points")
		)

		await tests.it("caps the budget by rarity while pricing only the actual bonuses", func() -> void:
			var budget: ItemBudget = ItemBudget.new()
			var limits: Array[int] = [200, 400, 600, 800, 1000, 1200]
			tests.check(Constants.ITEM_BUDGETS == limits and Constants.ITEM_BUDGETS == Constants.ACTIVE_SKILL_BUDGETS,
				"Items and active skills share one six-rarity budget scale")
			var item: ItemData = ItemData.new()
			item.id = "fixture_over_budget_item"
			item.strength_bonus = 5
			for slot: Constants.EquipmentSlotKind in [Constants.EquipmentSlotKind.HAND, Constants.EquipmentSlotKind.HEAD]:
				item.slot = slot
				for index: int in limits.size():
					item.rarity = index as Constants.Rarity
					tests.check(budget.limit(item) == limits[index], "Rarity alone selects the item budget: " + str(index))
			item.rarity = Constants.Rarity.COMMON
			tests.check(item.price == 200 and budget.validate_item(item).is_empty(),
				"Five strength computes a 200-coin price and exactly fits the common budget")
			item.health_bonus = 1
			var errors: PackedStringArray = budget.validate_item(item)
			tests.check(errors.size() == 1 and errors[0].contains(item.id) and errors[0].contains("208") and errors[0].contains("200"),
				"Exceeding the budget by one HP reports the item ID and actual and permitted costs")
			item.rarity = Constants.Rarity.UNCOMMON
			tests.check(item.price == 208 and budget.cost(item) == 208 and budget.validate_item(item).is_empty()
				and item.strength_bonus == 5 and item.health_bonus == 1,
				"A higher rarity permits the same authored bonuses without scaling the price up to the unused limit")
			item.health_bonus = 0
			tests.check(item.price == 200 and budget.validate_item(item).is_empty(),
				"Removing a bonus immediately lowers the computed price; unused uncommon budget is allowed")
		)

		await tests.it("charges hybrid weapons for both damage stats instead of granting a free second bonus", func() -> void:
			var budget: ItemBudget = ItemBudget.new()
			var physical: ItemData = ItemData.new()
			physical.slot = Constants.EquipmentSlotKind.HAND
			physical.rarity = Constants.Rarity.EPIC
			physical.strength_bonus = 12
			var magical: ItemData = physical.duplicate() as ItemData
			magical.strength_bonus = 0
			magical.magic_bonus = 12
			var hybrid: ItemData = physical.duplicate() as ItemData
			hybrid.strength_bonus = 6
			hybrid.magic_bonus = 6
			tests.check(budget.cost(physical) == 480 and budget.cost(magical) == 480 and budget.cost(hybrid) == 480,
				"Twelve strength, twelve intellect and six of each spend the same 480 points")
			tests.check(budget.validate_item(physical).is_empty() and budget.validate_item(magical).is_empty()
				and budget.validate_item(hybrid).is_empty(), "Each allocation fits the epic 800-point limit")
			hybrid.strength_bonus = 11
			hybrid.magic_bonus = 11
			tests.check(budget.cost(hybrid) == 880 and not budget.validate_item(hybrid).is_empty()
				and hybrid.strength_bonus == 11 and hybrid.magic_bonus == 11,
				"Eleven of each spends 880, fails the content check and is never silently normalized")
		)
	)
	await tests.describe("Skill budgets and text", func() -> void:
		await tests.it("prices combined effects without rewarding artificial splitting", func() -> void:
			var budget: SkillBudget = SkillBudget.new()
			var hit: SkillEffectData = SkillEffectData.new()
			hit.id = "fixture_hit"
			hit.display_name = "Hit"
			hit.magnitude = 1.0
			var skill: SkillData = SkillData.new()
			skill.effects = [hit]
			tests.check(budget.cost(skill) == 100.0, "A single direct 1.0 hit costs 1.0 × 100")
			tests.check(budget.breakdown(skill) == [{"parameter": "single_physical_damage", "magnitude": 1.0,
				"unit_price": 100, "cost": 100}],
				"A price breakdown contains only quantity, scalar unit price and their product")
			var half: SkillEffectData = hit.duplicate() as SkillEffectData
			half.magnitude = 0.5
			skill.effects = [half, half]
			tests.check(budget.cost(skill) == 100.0 and budget.breakdown(skill).size() == 1,
				"Splitting an identical single-target hit does not change its combined price")
			var area: SkillEffectData = half.duplicate() as SkillEffectData
			area.target = SkillEffectData.Target.ALL_OPPONENTS
			area.magnitude = 0.2
			skill.effects = [area, area]
			tests.check(budget.cost(skill) == 100.0, "Two 0.2 mass hits cost (0.2 + 0.2) × 250 without a base charge or discount")
			skill.effects = [area]
			tests.check(skill.price == 50, "One 0.2 mass hit costs exactly half as much as two")
			var combined: SkillEffectData = area.duplicate() as SkillEffectData
			combined.magnitude = 0.4
			skill.effects = [combined]
			tests.check(skill.price == 100, "A combined 0.4 mass hit costs the same as two 0.2 records")
			var noisy: SkillEffectData = area.duplicate() as SkillEffectData
			noisy.modified_stat = Constants.CombatStat.MAGIC
			noisy.modifier_sign = 1
			skill.effects = [area, noisy]
			tests.check(budget.cost(skill) == 100.0 and budget.breakdown(skill).size() == 1,
				"Unused modifier fields do not change a damage effect's unit price")
			var dot: SkillEffectData = half.duplicate() as SkillEffectData
			dot.kind = SkillEffectData.Kind.POISON
			dot.magnitude = 0.3
			dot.duration = 2
			skill.effects = [half, dot]
			tests.check(budget.cost(skill) == 98.0, "A 0.5 hit plus 0.3 poison over two ticks costs 50 + 48")
			var burning: SkillEffectData = dot.duplicate() as SkillEffectData
			burning.kind = SkillEffectData.Kind.BURN
			skill.effects = [dot, burning]
			tests.check(budget.cost(skill) == 96.0 and budget.breakdown(skill).size() == 1,
				"Periodic effects with the same damage type and recipient combine before pricing regardless of their visual name")
			var changed_prices: Dictionary[String, int] = Constants.SKILL_EFFECT_PRICES.duplicate()
			changed_prices["single_periodic_physical_damage"] = 90
			tests.check(SkillPricing.cost(skill.effects, changed_prices) == 108 and skill.price == 96
				and budget.cost(skill) == 96.0 and changed_prices["single_periodic_magical_damage"] == 80,
				"An explicitly supplied tariff changes only that calculation, not the shared purchase price")
			var slot: SkillSlotData = SkillSlotData.new()
			skill.slot = slot
			skill.effects = [half]
			tests.check(budget.validate_skill(skill).is_empty() and slot.accepts(skill),
				"An attack below its authoring budget passes the content check and fits its category")
			hit.magnitude = 2.1
			skill.effects = [hit]
			tests.check(not budget.validate_skill(skill).is_empty() and budget.cost(skill) == 210.0
				and slot.accepts(skill) and hit.magnitude == 2.1,
				"The test rejects an over-budget card without capping its effect or changing runtime slot compatibility")
			hit.magnitude = 0.1
			tests.check(skill.price == 10, "A small 0.1 hit costs ten coins without a minimum magnitude or base price")
			half.hidden = true
			skill.effects = [half]
			tests.check(budget.cost(skill) == 50.0 and SkillText.parameters(skill).is_empty() and SkillText.behavior(skill).is_empty(),
				"Hiding an effect removes its presented parameters and behavior but never its price")
			var permanent: SkillEffectData = SkillEffectData.new()
			permanent.id = "fixture_permanent"
			permanent.display_name = "Permanent bonus"
			permanent.kind = SkillEffectData.Kind.MODIFY_STAT
			permanent.modified_stat = Constants.CombatStat.MAGIC
			permanent.modifier_sign = 1
			permanent.magnitude = 0.2
			permanent.duration = -1
			skill.effects = [permanent]
			tests.check(permanent.validate().is_empty() and budget.cost(skill) < 0.0,
				"Permanent runtime bonuses are valid statuses but cannot become unpriced unlimited card effects")
			permanent.kind = SkillEffectData.Kind.ADD_STAT
			permanent.magnitude = 4.0
			tests.check(permanent.validate().is_empty() and budget.cost(skill) < 0.0,
				"Flat summoning-style bonuses are valid runtime effects rather than free budgeted card bonuses")
		)

		await tests.it("selects budgets by rarity and slot", func() -> void:
			tests.check(Constants.ORDINARY_ATTACK_BUDGETS == [100, 200, 300, 400, 500, 600]
				and Constants.ACTIVE_SKILL_BUDGETS == [200, 400, 600, 800, 1000, 1200]
				and Constants.ULTIMATE_BUDGETS == [1000, 2000, 3000, 4000, 5000, 6000],
				"All six campaign rarities have explicit independent budgets")
			var hit: SkillEffectData = SkillEffectData.new()
			hit.id = "rarity_budget_hit"
			hit.display_name = "Rarity budget hit"
			hit.magnitude = 4.0
			var slot: SkillSlotData = SkillSlotData.new()
			var skill: SkillData = SkillData.new()
			skill.slot = slot
			skill.effects = [hit]
			tests.check(not _budget.validate_skill(skill).is_empty() and slot.accepts(skill),
				"A common charged card fails the 200-point authoring budget without changing its compatible slot")
			skill.rarity = Constants.Rarity.UNCOMMON
			tests.check(_budget.limit(skill) == 400 and _budget.validate_skill(skill).is_empty() and slot.accepts(skill)
				and skill.price == 400 and _budget.cost(skill) == 400.0 and hit.magnitude == 4.0,
				"An uncommon card fits its 400-point budget without changing its authored effect")
			skill.rarity = Constants.Rarity.EPIC
			slot.kind = Constants.SkillKind.ULTIMATE
			tests.check(skill.price == 400 and _budget.limit(skill) == 4000 and _budget.validate_skill(skill).is_empty(),
				"A larger ultimate rarity cap leaves the same effects at their actual 400-coin purchase price")
			skill.rarity = Constants.Rarity.UNCOMMON
			slot.kind = Constants.SkillKind.ATTACK
			hit.magnitude = 4.1
			tests.check(not _budget.validate_skill(skill).is_empty() and skill.price == 410 and _budget.cost(skill) == 410.0
				and slot.accepts(skill),
				"The content check rejects an uncommon card above 400 points while runtime assignment remains category-only")
		)

		await tests.it("prices support duration and recipient scope from the authored effects", func() -> void:
			var buff: SkillEffectData = SkillEffectData.new()
			buff.kind = SkillEffectData.Kind.MODIFY_STAT
			buff.target = SkillEffectData.Target.SELF
			buff.modified_stat = Constants.CombatStat.MAGIC
			buff.modifier_sign = 1
			buff.magnitude = 0.2
			buff.duration = 3
			var freeze: SkillEffectData = SkillEffectData.new()
			freeze.kind = SkillEffectData.Kind.FREEZE
			freeze.target = SkillEffectData.Target.SELF
			freeze.magnitude = 1.0
			freeze.duration = 2
			var skill: SkillData = SkillData.new()
			skill.effects = [buff, freeze]
			tests.check(skill.price == 380, "A 20% self buff for three uses plus two cancelled actions costs 60 + 320")
			buff.target = SkillEffectData.Target.ALL_ALLIES
			tests.check(skill.price == 440, "The same buff for the whole party costs 120 + 320 regardless of live ally count")
			var shield: SkillEffectData = SkillEffectData.new()
			shield.kind = SkillEffectData.Kind.SHIELD
			shield.target = SkillEffectData.Target.SELF
			shield.magnitude = 2.0
			var cleanse: SkillEffectData = SkillEffectData.new()
			cleanse.kind = SkillEffectData.Kind.CLEANSE
			cleanse.target = SkillEffectData.Target.ALL_ALLIES
			cleanse.magnitude = 1.0
			skill.effects = [shield, cleanse]
			tests.check(skill.price == 600, "Two shield blocks and one party cleanse cost 400 + 200")
		)

		await tests.it("allows only summons in the pet slot", func() -> void:
			var skill: SkillData = preload("res://game_data/skill/common/basic_summon.tres").duplicate() as SkillData
			var tactic: SkillSlotData = preload("res://game_data/skill/slots/tactic.tres")
			var attack: SkillSlotData = preload("res://game_data/skill/slots/attack.tres")
			var defense: SkillSlotData = preload("res://game_data/skill/slots/support.tres")
			tests.check(skill.validate().is_empty() and tactic.accepts(skill)
				and not attack.accepts(skill) and not defense.accepts(skill),
				"Summoning belongs to the four-correct-answer support slot, not attack or mistake-based defense")
			skill.slot = attack
			tests.check(skill.validate().has("Player summoning requires the pet slot: summoner_first_helper")
				and skill.validate().has("Attack requires damage: summoner_first_helper"),
				"An authored attacking card cannot substitute summoning for damage")
			skill.slot = preload("res://game_data/skill/slots/ultimate.tres")
			tests.check(skill.validate().has("Player summoning requires the pet slot: summoner_first_helper"),
				"Even a larger ultimate budget cannot move summoning out of support")
		)

		await tests.it("prices and explains conditional final-form summon empowerment", func() -> void:
			var summon: SkillData = preload("res://game_data/skill/necropolis/skeleton.tres")
			var buffs: SkillData = SkillData.new()
			buffs.effects = summon.pet.final_form_effects
			tests.check(_budget.cost(summon) == 300.0 and _budget.cost(buffs) == 200.0,
				"A 200-point pet action adds 100 to summoning while the conditional 200-point final buff remains included")
			var description: String = SkillText.behavior(summon)
			tests.check(description.contains("до 3-й формы, затем сила +50% на 2 атаки")
				and description.contains("интеллект +50% на 2 атаки"),
				"The summon description explains both final-form buff amounts and their duration from authored effect data")
			var support: SkillData = preload("res://game_data/skill/common/basic_summon.tres")
			var shield_text: String = SkillText.behavior(support)
			tests.check(support.price == 200 and shield_text.contains("щит на 1 атаку")
				and not shield_text.contains("Характеристика") and not shield_text.contains("+100%"),
				"A support pet's final shield is included and described as a block, not an unknown hundred-percent stat")
		)

		await tests.it("charges stronger pet attacks and empowerment without a rarity markup", func() -> void:
			var hit: SkillEffectData = SkillEffectData.new()
			hit.magnitude = 1.0
			var attack: SkillData = SkillData.new()
			attack.pet_attack = true
			attack.effects = [hit]
			var actor: EnemyData = EnemyData.new()
			actor.skills = [attack]
			var strength: SkillEffectData = SkillEffectData.new()
			strength.kind = SkillEffectData.Kind.MODIFY_STAT
			strength.target = SkillEffectData.Target.PET
			strength.modified_stat = Constants.CombatStat.STRENGTH
			strength.modifier_sign = 1
			strength.magnitude = 0.5
			strength.duration = 2
			var intellect: SkillEffectData = strength.duplicate() as SkillEffectData
			intellect.modified_stat = Constants.CombatStat.MAGIC
			var pet: PetData = PetData.new()
			pet.actor = actor
			pet.upgrades = [actor, actor]
			pet.final_form_effects = [strength, intellect]
			var summon: SkillEffectData = SkillEffectData.new()
			summon.kind = SkillEffectData.Kind.SUMMON
			summon.target = SkillEffectData.Target.SELF
			var skill: SkillData = SkillData.new()
			skill.effects = [summon]
			skill.pet = pet
			tests.check(skill.price == 200,
				"The base summon includes a 100-point attack and conditional 200-point empowerment, not three attack payments")
			var stronger_hit: SkillEffectData = hit.duplicate() as SkillEffectData
			stronger_hit.magnitude = 3.0
			var stronger_attack: SkillData = attack.duplicate() as SkillData
			stronger_attack.effects = [stronger_hit]
			var final_form: EnemyData = actor.duplicate() as EnemyData
			final_form.skills = [stronger_attack]
			pet.upgrades[1] = final_form
			tests.check(skill.price == 400 and attack.price == 100 and stronger_attack.price == 300,
				"Only the strongest form's excess attack cost is charged: 200 + (300 − 100)")
			strength.duration = 4
			tests.check(skill.price == 500,
				"Extended final-form empowerment adds its 100-point excess: 200 + 200 + (300 − 200)")
			skill.rarity = Constants.Rarity.MYTHIC
			tests.check(skill.price == 500 and actor.skills[0].effects[0].magnitude == 1.0,
				"A higher rarity changes neither price nor the weaker form's shared effect")
			stronger_attack.rarity = Constants.Rarity.RARE
			tests.check(_budget.limit(stronger_attack) == 300 and _budget.validate_skill(stronger_attack).is_empty()
				and Constants.PET_ATTACK_BUDGETS == [100, 200, 300, 400, 500, 600],
				"A rare pet attack has a separate 300-point limit rather than a free power increase inside the summon")
			stronger_hit.magnitude = 3.1
			tests.check(skill.price == 510 and not _budget.validate_skill(stronger_attack).is_empty(),
				"An over-budget pet attack still raises the purchase cost and fails its own authoring limit")
			stronger_hit.duration = -1
			tests.check(skill.price == -1, "An unpriced pet attack makes the complete summon unpriced, not a free upgrade")
		)

		await tests.it("derives damage multipliers from authored effects", func() -> void:
			var effect: SkillEffectData = SkillEffectData.new()
			effect.magnitude = 1.2
			var skill: SkillData = SkillData.new()
			skill.effects = [effect]
			var stats: Dictionary[int, int] = {Constants.CombatStat.STRENGTH: 5, Constants.CombatStat.MAGIC: 9}
			var parameters: Array[Dictionary] = SkillText.parameters(skill, 5, stats)
			tests.check(parameters[0].value == "×1.2" and parameters[0].icon == SkillText.stat_icon(Constants.CombatStat.STRENGTH)
				and parameters[0].icon == preload("res://assets/battle/icons/stats/strength.png")
				and parameters[0].icon != parameters[0].effect_icon
				and parameters[0].effect_icon == preload("res://assets/battle/icons/rough/attack.png")
				and parameters[0].title == "Физический урон" and parameters[0].formula == "×1.2 = 6"
				and parameters[0].meaning.contains("Сила ×1.2 = 6"),
				"A physical formula starts from the biceps strength stat rather than the sword damage icon")
			tests.check(SkillText.parameters(skill)[0].value == "×1.2"
				and SkillText.parameters(skill, 0)[0].value == "×1.2"
				and SkillText.parameters(skill, 10)[0].value == "×1.2",
				"Unknown, zero and changed strength retain the skill's authored multiplier")
			tests.check(SkillText.parameters(skill, 0)[0].formula == "×1.2 = 0"
				and SkillText.parameters(skill, 10)[0].formula == "×1.2 = 12",
				"The displayed result follows current strength and preserves zero source damage")
			effect.magnitude = 2.0
			parameters = SkillText.parameters(skill, 5, stats)
			tests.check(parameters[0].value == "×2" and parameters[0].meaning.contains("Сила ×2 = 10"),
				"Whole multipliers and displayed results do not contain a redundant decimal zero")
			effect.damage_type = SkillEffectData.DamageType.MAGICAL
			effect.magnitude = 0.8
			parameters = SkillText.parameters(skill, 5, stats)
			tests.check(parameters[0].value == "×0.8" and parameters[0].icon == SkillText.stat_icon(Constants.CombatStat.MAGIC)
				and parameters[0].icon != parameters[0].effect_icon
				and parameters[0].effect_icon == preload("res://assets/battle/icons/stats/magical_damage.png")
				and parameters[0].title == "Магический урон" and parameters[0].formula == "×0.8 = 7"
				and parameters[0].icon == preload("res://assets/battle/icons/stats/intelligence.png")
				and parameters[0].meaning.contains("Интеллект ×0.8 = 7"),
				"Magical skill parameters identify intellect with a brain rather than using the caster's strength")
			effect.kind = SkillEffectData.Kind.POISON
			effect.display_name = "Яд"
			effect.damage_type = SkillEffectData.DamageType.PHYSICAL
			effect.magnitude = 0.3
			effect.duration = 3
			parameters = SkillText.parameters(skill, 5, stats)
			tests.check(parameters.size() == 1 and parameters[0].value == "×0.3" and parameters[0].meaning.contains("за ход")
				and parameters[0].icon == SkillText.stat_icon(Constants.CombatStat.STRENGTH)
				and parameters[0].duration_value == "3" and parameters[0].duration_metric == "ticks"
				and parameters[0].title == "Яд" and parameters[0].formula == "×0.3 = 2"
				and parameters[0].effect_icon == preload("res://assets/battle/icons/skills/poison.png")
				and SkillText.modifier_icon(effect) == null
				and parameters[0].details == "Наносит урон ядом одному врагу каждый ход. Действует 3 хода.",
				"Poison uses strength in its formula while its description explains damage per turn and duration")
			effect.kind = SkillEffectData.Kind.BURN
			effect.damage_type = SkillEffectData.DamageType.MAGICAL
			effect.display_name = "Ожог"
			parameters = SkillText.parameters(skill, 5, stats)
			tests.check(parameters[0].effect_icon == preload("res://assets/battle/icons/skills/fireball.png")
				and parameters[0].icon == SkillText.stat_icon(Constants.CombatStat.MAGIC)
				and parameters[0].title == "Ожог" and parameters[0].formula == "×0.3 = 3",
				"Magical periodic damage has its own consistent icon while the formula still identifies magic as its source")
			effect.kind = SkillEffectData.Kind.REFLECT
			effect.damage_type = SkillEffectData.DamageType.MAGICAL
			effect.magnitude = 0.4
			effect.duration = 2
			parameters = SkillText.parameters(skill, 5, stats)
			tests.check(parameters.size() == 1 and parameters[0].value == "×0.4" and parameters[0].meaning.contains("Отражение")
				and parameters[0].icon == SkillText.stat_icon(Constants.CombatStat.MAGIC)
				and parameters[0].duration_value == "2" and parameters[0].duration_metric == "charges",
				"Reflection shows its damage multiplier separately from its response charges")
			effect.kind = SkillEffectData.Kind.HEAL
			effect.target = SkillEffectData.Target.SELF
			effect.magnitude = 0.2
			parameters = SkillText.parameters(skill, 5, stats)
			tests.check(parameters[0].value == "20%" and parameters[0].details == "Восстанавливает себе часть максимального здоровья.",
				"Healing remains a fraction of recipient maximum health, not a strength or magic multiplier")
			effect.magnitude = 1.0
			tests.check(SkillText.parameters(skill)[0].details == "Восстанавливает себе всё здоровье.",
				"Full healing is described as restoring all health rather than a partial heal")
		)

		await tests.it("distinguishes damage elements by their symbols", func() -> void:
			var effect: SkillEffectData = SkillEffectData.new()
			effect.id = "fixture_damage_symbol"
			effect.display_name = "Урон"
			effect.magnitude = 0.6
			effect.damage_type = SkillEffectData.DamageType.MAGICAL
			var skill: SkillData = SkillData.new()
			skill.effects = [effect]
			var stats: Dictionary[int, int] = {Constants.CombatStat.STRENGTH: 17, Constants.CombatStat.MAGIC: 9}
			var caster_stats: CharacterData = CharacterData.new()
			caster_stats.max_health = 20
			caster_stats.strength = 17
			caster_stats.magic = 9
			var caster: BattleCombatantState = BattleCombatantState.new()
			caster.configure(caster_stats, [20], 0)
			var target_stats: CharacterData = CharacterData.new()
			target_stats.max_health = 20
			target_stats.physical_defense = 10
			target_stats.magic_defense = 30
			var target: BattleCombatantState = BattleCombatantState.new()
			target.configure(target_stats, [20], 0)
			var symbols: Dictionary[int, Texture2D] = {
				Constants.DamageSymbol.PHYSICAL: preload("res://assets/battle/icons/rough/attack.png"),
				Constants.DamageSymbol.MAGICAL: preload("res://assets/battle/icons/stats/magical_damage.png"),
				Constants.DamageSymbol.POISON: preload("res://assets/battle/icons/skills/poison.png"),
				Constants.DamageSymbol.FIRE: preload("res://assets/battle/icons/skills/fireball.png"),
				Constants.DamageSymbol.BLEEDING: preload("res://assets/battle/icons/damage/bleeding.png"),
				Constants.DamageSymbol.WATER: preload("res://assets/battle/icons/damage/water.png"),
				Constants.DamageSymbol.LIGHTNING: preload("res://assets/battle/icons/skills/lightning.png"),
				Constants.DamageSymbol.WIND: preload("res://assets/battle/icons/damage/wind.png"),
			}
			for symbol: int in symbols:
				effect.damage_symbol = symbol as Constants.DamageSymbol
				var parameter: Dictionary = SkillText.parameters(skill, 17, stats)[0]
				var result: SkillEffectResult = BattleBalance.apply(skill, caster, [target], 0, 1)
				tests.check(effect.validate().is_empty() and parameter.effect_icon == symbols[symbol]
					and parameter.icon == preload("res://assets/battle/icons/stats/intelligence.png")
					and parameter.formula == "×0.6 = 5" and result.damage == [1] and _budget.cost(skill) == 60.0,
					"A damage symbol changes only presentation, not the intellect source, magic defense or price: " + str(symbol))
			effect.damage_symbol = Constants.DamageSymbol.WATER
			effect.damage_type = SkillEffectData.DamageType.PHYSICAL
			var physical: Dictionary = SkillText.parameters(skill, 17, stats)[0]
			tests.check(physical.effect_icon == symbols[Constants.DamageSymbol.WATER]
				and physical.icon == preload("res://assets/battle/icons/stats/strength.png")
				and physical.formula == "×0.6 = 10"
				and BattleBalance.apply(skill, caster, [target], 0, 1).damage == [1],
				"The same water symbol can show a strength calculation without changing which defense applies")
			effect.kind = SkillEffectData.Kind.HEAL
			tests.check(not effect.validate().is_empty(), "Healing cannot claim an authored damage symbol")
			effect.damage_symbol = Constants.DamageSymbol.DEFAULT
			tests.check(effect.validate().is_empty(), "A non-damage effect uses its own action icon")
			effect.set("damage_symbol", 999)
			tests.check(not effect.validate().is_empty(), "The content boundary rejects an unknown damage symbol")
			tests.check(SkillText.stat_name(Constants.CombatStat.MAGIC) == "Интеллект"
				and Constants.STAT_NAMES[Constants.STAT_IDS.find("magic")] == "Интеллект",
				"The stable magic field is presented as intellect in stat names and equipment")
		)

		await tests.it("describes player skills from their actual effects", func() -> void:
			var shield: SkillEffectData = SkillEffectData.new()
			shield.kind = SkillEffectData.Kind.SHIELD
			shield.target = SkillEffectData.Target.SELF
			var summon: SkillEffectData = SkillEffectData.new()
			summon.kind = SkillEffectData.Kind.SUMMON
			summon.target = SkillEffectData.Target.SELF
			var poison: SkillEffectData = SkillEffectData.new()
			poison.kind = SkillEffectData.Kind.POISON
			poison.display_name = "Яд"
			poison.magnitude = 0.3
			poison.duration = 2
			var pet: PetData = PetData.new()
			pet.display_name = "Росток"
			var skill: SkillData = SkillData.new()
			skill.pet = pet
			skill.effects = [shield, summon, poison]
			var parameters: Array[Dictionary] = SkillText.parameters(skill, 5)
			tests.check(parameters[0].effect_icon == SkillText.EFFECT_ICONS[SkillEffectData.Kind.SHIELD]
				and parameters[0].icon == null and parameters[0].formula == "1"
				and parameters[0].details == "Блокирует следующую атаку.",
				"The shield entry presents its icon and count with only its actual action")
			tests.check(parameters[1].effect_icon == SkillText.EFFECT_ICONS[SkillEffectData.Kind.SUMMON]
				and parameters[1].icon == null
				and parameters[1].details == "Росток действует после верного ответа и принимает одиночные удары вместо панды.\nПовторный призыв: развитие до 3-й формы, затем сила +50% на 2 атаки, интеллект +50% на 2 атаки.",
				"Summoning explains the pet's combat role, three forms and the final-form alternative with exact buff amounts")
			var text: String = SkillText.behavior(skill) + "\n" + SkillText.facts(skill, 5)
			for technical_note: String in ["до защиты", "округлен", "гибели", "теряются", "пропадают", "повторный призыв", "бюджет", "тиков"]:
				tests.check(not text.contains(technical_note), "Player-facing descriptions and tooltips omit technical notes: " + technical_note)
			poison.duration = 1
			tests.check(SkillText.parameters(skill)[2].details.ends_with("Действует 1 ход."), "A one-turn duration reads naturally")
			poison.duration = 5
			tests.check(SkillText.parameters(skill)[2].details.ends_with("Действует 5 ходов."), "A five-turn duration reads naturally")
		)

		await tests.it("describes enemy skills from their actual effects", func() -> void:
			var hit: SkillEffectData = SkillEffectData.new()
			hit.magnitude = 1.2
			var weakness: SkillEffectData = SkillEffectData.new()
			weakness.kind = SkillEffectData.Kind.MODIFY_STAT
			weakness.modified_stat = Constants.CombatStat.STRENGTH
			weakness.magnitude = 0.3
			weakness.duration = 2
			var skill: SkillData = SkillData.new()
			skill.effects = [hit, weakness]
			var enemy: Array[Dictionary] = SkillText.parameters(skill, 9, {}, true)
			var player: Array[Dictionary] = SkillText.parameters(skill, 9)
			tests.check(enemy[0].details == "Наносит физический урон панде или её питомцу."
				and enemy[1].details == "Снижает силу у панды или её питомца на 2 атаки."
				and player[0].details == "Наносит физический урон одному врагу."
				and player[1].details == "Снижает силу у одного врага на 2 атаки.",
				"Enemy descriptions name the panda or pet as their recipient without changing the shop's player-facing wording")
			tests.check(enemy[0].formula == "×1.2 = 11" and enemy[0].formula == player[0].formula
				and enemy[0].icon == player[0].icon and enemy[0].effect_icon == player[0].effect_icon
				and enemy[1].formula == "−30%" and enemy[1].effect_icon == SkillText.DEBUFF,
				"Changing text perspective preserves the same whole-number calculation, source-stat icon and effect symbols")
			hit.kind = SkillEffectData.Kind.POISON
			hit.duration = 2
			hit.target = SkillEffectData.Target.ALL_OPPONENTS
			weakness.target = SkillEffectData.Target.SELF
			weakness.modifier_sign = 1
			enemy = SkillText.parameters(skill, 9, {}, true)
			tests.check(enemy[0].details == "Наносит урон ядом панде и её питомцу каждый ход. Действует 2 хода."
				and enemy[1].details == "Повышает силу у себя на 2 атаки.",
				"Enemy mass damage distinguishes both player-side recipients while a self buff still describes its actual owner")
			tests.check(hit.target == SkillEffectData.Target.ALL_OPPONENTS and weakness.target == SkillEffectData.Target.SELF,
				"Presentation context never rewrites the skill's authored targeting")
		)

		await tests.it("matches modifier icons and wording to their recipients", func() -> void:
			var effect: SkillEffectData = SkillEffectData.new()
			effect.kind = SkillEffectData.Kind.MODIFY_STAT
			effect.modified_stat = Constants.CombatStat.PHYSICAL_DEFENSE
			effect.modifier_sign = -1
			effect.magnitude = 0.3
			effect.duration = 2
			effect.target = SkillEffectData.Target.OPPONENT
			var skill: SkillData = SkillData.new()
			skill.effects = [effect]
			var parameter: Dictionary = SkillText.parameters(skill)[0]
			tests.check(parameter.value == "−30%" and SkillText.modifier_icon(effect) == SkillText.DEBUFF
				and parameter.effect_icon == SkillText.DEBUFF
				and parameter.details == "Снижает физическую защиту у одного врага на 2 входящих попадания."
				and parameter.icon == SkillText.stat_icon(Constants.CombatStat.PHYSICAL_DEFENSE)
				and SkillText.behavior(skill) == "−30% — Снижает физическую защиту у одного врага на 2 входящих попадания.",
				"A defense reduction is named explicitly and explains its enemy recipient without target-icon decoding")
			effect.modified_stat = Constants.CombatStat.MAGIC_DEFENSE
			effect.modifier_sign = 1
			effect.target = SkillEffectData.Target.SELF
			parameter = SkillText.parameters(skill)[0]
			tests.check(parameter.value == "+30%" and SkillText.modifier_icon(effect) == SkillText.BUFF
				and parameter.effect_icon == SkillText.BUFF
				and parameter.details == "Повышает магическую защиту у себя на 2 входящих попадания."
				and parameter.icon == SkillText.stat_icon(Constants.CombatStat.MAGIC_DEFENSE)
				and parameter.icon != SkillText.stat_icon(Constants.CombatStat.MAGIC)
				and parameter.icon != SkillText.stat_icon(Constants.CombatStat.PHYSICAL_DEFENSE),
				"A self magic-defense buff has a readable label and a magical shield distinct from magic and physical defense")
			effect.modified_stat = Constants.CombatStat.STRENGTH
			effect.modifier_sign = -1
			effect.target = SkillEffectData.Target.ALL_OPPONENTS
			parameter = SkillText.parameters(skill)[0]
			tests.check(parameter.value == "−30%" and SkillText.modifier_icon(effect) == SkillText.DEBUFF
				and parameter.icon == SkillText.stat_icon(Constants.CombatStat.STRENGTH)
				and parameter.details == "Снижает силу у всех врагов на 2 атаки.",
				"Mass weakening names the strength stat, not an outgoing damage or vulnerability multiplier")
		)

		await tests.it("changes only the specified stats when applying modifiers", func() -> void:
			var effect: SkillEffectData = SkillEffectData.new()
			effect.id = "fixture_stat_modifier"
			effect.display_name = "Изменение характеристики"
			effect.kind = SkillEffectData.Kind.MODIFY_STAT
			effect.magnitude = 0.2
			effect.duration = 2
			for stat: Constants.CombatStat in [Constants.CombatStat.STRENGTH, Constants.CombatStat.MAGIC,
					Constants.CombatStat.PHYSICAL_DEFENSE, Constants.CombatStat.MAGIC_DEFENSE]:
				effect.modified_stat = stat
				tests.check(effect.validate().is_empty(), "A modifier accepts the actual combat stat: " + SkillText.stat_name(stat))
			# Resource serialization uses integer IDs. These IDs are not combat stats.
			for invalid_stat: int in [0, 3, 5, 6, 8, 9, 10, 11]:
				effect.set("modified_stat", invalid_stat)
				tests.check(not effect.validate().is_empty(), "A modifier rejects missing, summoning, damage and vulnerability stat IDs: " + str(invalid_stat))
			tests.check(Constants.CombatStat.PHYSICAL_DEFENSE == 4 and Constants.CombatStat.MAGIC_DEFENSE == 7,
				"Both defense IDs remain stable in authored resources")
			effect.modified_stat = Constants.CombatStat.STRENGTH
			effect.kind = SkillEffectData.Kind.WEAKEN
			tests.check(effect.validate().is_empty() and effect.changes_stat() and effect.is_debuff(),
				"Weakening follows the same explicit stat-only modifier contract")
		)

		await tests.it("formats whole stats without fractional noise", func() -> void:
			tests.check(SkillText.stat_number(5.0) == "5" and SkillText.stat_number(0.0) == "0",
				"Whole player stats display as 5 and 0, never as 5.0 and 0.0")
			tests.check(SkillText.stat_number(5.4) == "5" and SkillText.stat_number(5.5) == "6",
				"The stat display rounds to whole values without changing the precision of combat calculations")
		)

	)
	await tests.finish()
