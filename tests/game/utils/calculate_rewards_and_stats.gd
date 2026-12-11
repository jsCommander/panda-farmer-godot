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
			hit.damage_multiplier = 8.0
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
			hit.damage_multiplier = 1.0
			result = BattleBalance.apply(skill, StoryBattle.actor(20, 1), [target], 0, 1)
			tests.check(result.damage == [1], "Defense above a positive hit leaves the one-HP damage floor")
		)

		await tests.it("rounds each damage and healing result to whole HP", func() -> void:
			var caster: BattleCombatantState = StoryBattle.actor(20, 1)
			var target: BattleCombatantState = StoryBattle.actor(20, 1)
			var hit: SkillEffectData = SkillEffectData.new()
			var skill: SkillData = SkillData.new()
			skill.effects = [hit]
			var multipliers: Array[float] = [0.1, 1.4, 1.5, 1.6]
			var damages: Array[int] = [1, 1, 2, 2]
			for index: int in multipliers.size():
				hit.damage_multiplier = multipliers[index]
				var result: SkillEffectResult = BattleBalance.apply(skill, caster, [target], 0, 1)
				tests.check(result.damage == [damages[index]] and result.opponents[0].health == 20 - damages[index],
					"Positive damage rounds to the nearest whole HP with a minimum of one: " + str(multipliers[index]))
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
			var patient: BattleCombatantState = StoryBattle.actor(15, 1)
			patient.health = 1
			var fractions: Array[float] = [0.1, 0.2, 0.3]
			var healing: Array[int] = [2, 3, 5]
			for index: int in fractions.size():
				heal.heal_fraction = fractions[index]
				var result: SkillEffectResult = BattleBalance.apply(skill, patient, [], -1, 1)
				tests.check(result.healing == healing[index] and result.caster.health == 1 + healing[index],
					"Healing rounds the recipient-maximum percentage to whole HP without a stored remainder: " + str(fractions[index]))
			patient = StoryBattle.actor(10, 1)
			patient.health = 1
			heal.heal_fraction = 0.01
			var small: SkillEffectResult = BattleBalance.apply(skill, patient, [], -1, 1)
			tests.check(small.healing == 0 and small.caster.health == 1,
				"A percentage below half an HP rounds to zero without a flat bonus or minimum")
			patient = StoryBattle.actor(3, 1)
			patient.health = 2
			heal.heal_fraction = 1.0
			var capped: SkillEffectResult = BattleBalance.apply(skill, patient, [], -1, 1)
			tests.check(capped.healing == 1 and capped.caster.health == 3,
				"Whole-HP healing never raises the recipient above maximum health")
			var full: SkillEffectResult = BattleBalance.apply(skill, capped.caster, [], -1, 1)
			tests.check(full.healing == 0 and full.caster.health == 3,
				"Healing a full-health actor restores zero instead of an artificial minimum HP")
		)

		await tests.it("heals only the recipient-maximum percentage without overhealing or reviving", func() -> void:
			var heal: SkillEffectData = SkillEffectData.new()
			heal.kind = SkillEffectData.Kind.HEAL
			heal.target = SkillEffectData.Target.SELF
			heal.heal_fraction = 0.2
			var skill: SkillData = SkillData.new()
			skill.effects = [heal]
			var patient: BattleCombatantState = StoryBattle.actor(10, 1)
			patient.health = 1
			var small: SkillEffectResult = BattleBalance.apply(skill, patient, [], -1, 1)
			tests.check(small.healing == 2 and small.caster.health == 3 and patient.health == 1,
				"A twenty-percent heal restores two of ten maximum HP without changing its input")
			patient = StoryBattle.actor(40, 1)
			patient.health = 1
			var scaled: SkillEffectResult = BattleBalance.apply(skill, patient, [], -1, 1)
			tests.check(scaled.healing == 8 and scaled.caster.health == 9,
				"A larger forty-HP recipient receives eight HP from the same twenty-percent heal")
			patient.health = 39
			var capped: SkillEffectResult = BattleBalance.apply(skill, patient, [], -1, 1)
			tests.check(capped.healing == 1 and capped.caster.health == 40,
				"Percentage healing cannot restore more HP than the recipient is missing")
			var full: SkillEffectResult = BattleBalance.apply(skill, capped.caster, [], -1, 1)
			tests.check(full.healing == 0 and full.caster.health == 40,
				"Healing never adds health to an already full recipient")
			patient.health = 0
			var defeated: SkillEffectResult = BattleBalance.apply(skill, patient, [], -1, 1)
			tests.check(defeated.healing == 0 and defeated.caster.health == 0,
				"Healing does not revive a defeated actor")
		)

		await tests.it("applies shields after defense", func() -> void:
			var target: BattleCombatantState = StoryBattle.actor(20, 1, 3)
			var shield: SkillEffectData = SkillEffectData.new()
			shield.kind = SkillEffectData.Kind.SHIELD
			shield.shield_hp = 8
			target.gain_shield(shield, 0)
			var hit: SkillEffectData = SkillEffectData.new()
			hit.kind = SkillEffectData.Kind.DAMAGE
			hit.damage_multiplier = 8.0
			var skill: SkillData = SkillData.new()
			skill.effects = [hit]
			var result: SkillEffectResult = BattleBalance.apply(skill, StoryBattle.actor(20, 1), [target], 0, 1)
			tests.check(result.damage == [0] and result.opponents[0].health == 20 and result.absorbed == 5
				and result.opponents[0].shield_amount() == 3,
				"Eight raw damage minus three defense spends five of eight shield HP, not one block")
			var pierced: SkillEffectResult = BattleBalance.apply(skill, StoryBattle.actor(20, 1), result.opponents, 0, 2)
			tests.check(pierced.damage == [2] and pierced.opponents[0].health == 18 and pierced.absorbed == 3
				and pierced.opponents[0].shield_amount() == 0 and pierced.opponents[0].data.physical_defense == 3,
				"The next five damage spends the three remaining shield HP and carries two through to health")
			hit.damage_multiplier = 80.0
			var lethal: SkillEffectResult = BattleBalance.apply(skill, StoryBattle.actor(20, 1), [target], 0, 3)
			tests.check(lethal.opponents[0].health == 0 and lethal.absorbed == 8 and lethal.damage == [20],
				"A strong hit can exhaust the shield and kill its owner in the same attack")
			tests.check(target.health == 20 and target.shield_amount() == 8, "Live inputs remain unchanged until their owner applies the result")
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
			var topic: LearningTopic = LearningTopic.new()
			topic.id = "fixture_topic"
			var lesson: CampaignLevelData = CampaignLevelData.new()
			lesson.id = "lesson"
			lesson.topic = topic
			var boss: CampaignLevelData = CampaignLevelData.new()
			boss.id = "boss"
			boss.is_boss = true
			var next_lesson: CampaignLevelData = CampaignLevelData.new()
			next_lesson.id = "next_lesson"
			next_lesson.topic = topic
			var first: ZoneData = ZoneData.new()
			first.id = "first"
			first.levels = [lesson, boss]
			var next: ZoneData = ZoneData.new()
			next.id = "next"
			next.levels = [next_lesson]
			var campaign: CampaignData = CampaignData.new()
			campaign.zones = [first, next]
			campaign.learning_course.topics = {topic.id: topic}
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

		await tests.it("awards gold at eighty-five percent only on victory", func() -> void:
			var reward: BattleReward = BattleBalance.reward(Constants.BattleOutcome.VICTORY, 20, 17)
			tests.check(reward.rating == Constants.LevelState.GOLD, "Exactly eighty-five percent earns a trophy")
			reward = BattleBalance.reward(Constants.BattleOutcome.VICTORY, 100, 84)
			tests.check(reward.rating == Constants.LevelState.COMPLETED, "Eighty-four percent completes a level without a trophy")
			reward = BattleBalance.reward(Constants.BattleOutcome.VICTORY, 10, 7)
			tests.check(reward.rating == Constants.LevelState.COMPLETED, "Seventy percent gives ordinary completion")
			reward = BattleBalance.reward(Constants.BattleOutcome.VICTORY, 10, 6)
			tests.check(reward.rating == Constants.LevelState.COMPLETED, "A victory below seventy percent still completes the level")
			reward = BattleBalance.reward(Constants.BattleOutcome.VICTORY, 0, 0)
			tests.check(reward.rating == Constants.LevelState.COMPLETED, "A victory with no answers cannot manufacture a gold trophy")
			reward = BattleBalance.reward(Constants.BattleOutcome.VICTORY, 10, 10)
			tests.check(reward.rating == Constants.LevelState.GOLD, "Perfect accuracy earns a trophy on victory")
			reward = BattleBalance.reward(Constants.BattleOutcome.DEFEAT, 10, 3)
			tests.check(reward.rating == Constants.LevelState.UNLOCKED, "Defeat does not complete the level")
			reward = BattleBalance.reward(Constants.BattleOutcome.DEFEAT, 10, 10)
			tests.check(reward.rating == Constants.LevelState.UNLOCKED, "Even perfect accuracy cannot award a trophy for a defeat")
			reward = BattleBalance.reward(Constants.BattleOutcome.ACTIVE, 10, 10)
			tests.check(reward.rating == Constants.LevelState.UNLOCKED, "An active battle cannot produce a reward")
		)

		await tests.it("formats whole and fractional accuracy percentages", func() -> void:
			tests.check(ProgressionUtils.percent(0.9) == "90" and ProgressionUtils.percent(0.955) == "95,5"
				and ProgressionUtils.percent(1.0) == "100",
				"Accuracy and requirement text preserve fractional percentages without a redundant decimal")
		)

	)
	await tests.describe("Equipment prices", func() -> void:
		await tests.it("charges each of the five stats its own price in either slot", func() -> void:
			var stats: Array[String] = ["health_bonus", "strength_bonus", "physical_defense_bonus", "magic_defense_bonus", "magic_bonus"]
			var prices: Array[int] = [8, 40, 16, 16, 40]
			var item: ItemData = ItemData.new()
			for slot: Constants.EquipmentSlotKind in [Constants.EquipmentSlotKind.HAND, Constants.EquipmentSlotKind.HEAD]:
				item.slot = slot
				for index: int in stats.size():
					item.set(stats[index], 1)
					tests.check(item.price == prices[index],
						"One point of %s determines its computed price in either slot: %d" % [stats[index], prices[index]])
					item.set(stats[index], 0)
			item.health_bonus = 1
			item.strength_bonus = 3
			item.magic_bonus = 1
			item.physical_defense_bonus = 1
			item.magic_defense_bonus = 1
			tests.check(item.price == 200, "Mixed bonuses pay 8 + 120 + 40 + 16 + 16")
			item.physical_defense_bonus = 2
			item.magic_defense_bonus = 0
			tests.check(item.price == 200,
				"The two defenses can differ and each spends only its own priced points")
		)

		await tests.it("charges hybrid weapons for both damage stats instead of granting a free second bonus", func() -> void:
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
			tests.check(physical.price == 480 and magical.price == 480 and hybrid.price == 480,
				"Twelve strength, twelve intellect and six of each spend the same 480 points")
			hybrid.strength_bonus = 11
			hybrid.magic_bonus = 11
			tests.check(hybrid.price == 880
				and hybrid.strength_bonus == 11 and hybrid.magic_bonus == 11,
				"Eleven of each costs 880 and is never silently normalized by the price calculation")
		)
	)
	await tests.describe("Skill prices and text", func() -> void:
		await tests.it("prices healing by its percentage and scope", func() -> void:
			var heal: SkillEffectData = SkillEffectData.new()
			heal.kind = SkillEffectData.Kind.HEAL
			heal.target = SkillEffectData.Target.SELF
			heal.heal_fraction = 0.1
			var tariffs: Dictionary[String, int] = {"single_heal": 1000, "mass_heal": 2000}
			tests.check(SkillPricing.cost([heal], tariffs) == 100,
				"A ten-percent single heal pays its fraction's tariff without a minimum or flat charge")
			heal.heal_fraction = 0.3
			tests.check(SkillPricing.cost([heal], tariffs) == 300,
				"A stronger percentage pays proportionally")
			heal.target = SkillEffectData.Target.ALL_ALLIES
			heal.heal_fraction = 0.1
			tests.check(SkillPricing.cost([heal], tariffs) == 200,
				"A party heal pays its percentage's mass tariff without multiplying it by the number of living allies")
		)

		await tests.it("prices combined effects without rewarding artificial splitting", func() -> void:
			var hit: SkillEffectData = SkillEffectData.new()
			hit.id = "fixture_hit"
			hit.display_name = "Hit"
			hit.damage_multiplier = 1.0
			var skill: SkillData = SkillData.new()
			skill.effects = [hit]
			tests.check(skill.price == 100, "A single direct 1.0 hit costs 1.0 × 100")
			tests.check(SkillPricing.breakdown(skill.effects) == [{"parameter": "single_physical_damage", "quantity": 1.0,
				"unit_price": 100, "cost": 100}],
				"A price breakdown contains only quantity, scalar unit price and their product")
			var half: SkillEffectData = hit.duplicate() as SkillEffectData
			half.damage_multiplier = 0.5
			skill.effects = [half, half]
			tests.check(skill.price == 100 and SkillPricing.breakdown(skill.effects).size() == 1,
				"Splitting an identical single-target hit does not change its combined price")
			var area: SkillEffectData = half.duplicate() as SkillEffectData
			area.target = SkillEffectData.Target.ALL_OPPONENTS
			area.damage_multiplier = 0.2
			skill.effects = [area, area]
			tests.check(skill.price == 100, "Two 0.2 mass hits cost (0.2 + 0.2) × 250 without a base charge or discount")
			skill.effects = [area]
			tests.check(skill.price == 50, "One 0.2 mass hit costs exactly half as much as two")
			var combined: SkillEffectData = area.duplicate() as SkillEffectData
			combined.damage_multiplier = 0.4
			skill.effects = [combined]
			tests.check(skill.price == 100, "A combined 0.4 mass hit costs the same as two 0.2 records")
			var noisy: SkillEffectData = area.duplicate() as SkillEffectData
			noisy.modified_stat = Constants.CombatStat.MAGIC
			noisy.modifier_sign = 1
			skill.effects = [area, noisy]
			tests.check(skill.price == 100 and SkillPricing.breakdown(skill.effects).size() == 1,
				"Unused modifier fields do not change a damage effect's unit price")
			var dot: SkillEffectData = half.duplicate() as SkillEffectData
			dot.kind = SkillEffectData.Kind.POISON
			dot.damage_multiplier = 0.3
			dot.duration = 2
			skill.effects = [half, dot]
			tests.check(skill.price == 98, "A 0.5 hit plus 0.3 poison over two ticks costs 50 + 48")
			var burning: SkillEffectData = dot.duplicate() as SkillEffectData
			burning.kind = SkillEffectData.Kind.BURN
			skill.effects = [dot, burning]
			tests.check(skill.price == 96 and SkillPricing.breakdown(skill.effects).size() == 1,
				"Periodic effects with the same damage type and recipient combine before pricing regardless of their visual name")
			var changed_prices: Dictionary[String, int] = Constants.SKILL_EFFECT_PRICES.duplicate()
			changed_prices["single_periodic_physical_damage"] = 90
			tests.check(SkillPricing.cost(skill.effects, changed_prices) == 108 and skill.price == 96
				and changed_prices["single_periodic_magical_damage"] == 80,
				"An explicitly supplied tariff changes only that calculation, not the shared purchase price")
			hit.damage_multiplier = 0.1
			skill.effects = [hit]
			tests.check(skill.price == 10, "A small 0.1 hit costs ten coins without a minimum multiplier or base price")
			half.hidden = true
			skill.effects = [half]
			tests.check(skill.price == 50 and SkillText.parameters(skill).is_empty() and SkillText.behavior(skill).is_empty(),
				"Hiding an effect removes its presented parameters and behavior but never its price")
			var permanent: SkillEffectData = SkillEffectData.new()
			permanent.id = "fixture_permanent"
			permanent.display_name = "Permanent bonus"
			permanent.kind = SkillEffectData.Kind.MODIFY_STAT
			permanent.modified_stat = Constants.CombatStat.MAGIC
			permanent.modifier_sign = 1
			permanent.stat_change_fraction = 0.2
			permanent.duration = -1
			skill.effects = [permanent]
			tests.check(skill.price < 0,
				"Permanent runtime bonuses cannot become unpriced unlimited card effects")
			permanent.kind = SkillEffectData.Kind.ADD_STAT
			permanent.stat_change_points = 4
			tests.check(skill.price < 0,
				"Flat summoning-style bonuses cannot become free budgeted card bonuses")
		)

		await tests.it("prices support duration and recipient scope from the authored effects", func() -> void:
			var buff: SkillEffectData = SkillEffectData.new()
			buff.kind = SkillEffectData.Kind.MODIFY_STAT
			buff.target = SkillEffectData.Target.SELF
			buff.modified_stat = Constants.CombatStat.MAGIC
			buff.modifier_sign = 1
			buff.stat_change_fraction = 0.2
			buff.duration = 3
			var freeze: SkillEffectData = SkillEffectData.new()
			freeze.kind = SkillEffectData.Kind.FREEZE
			freeze.target = SkillEffectData.Target.OPPONENT
			freeze.duration = 2
			var skill: SkillData = SkillData.new()
			skill.effects = [buff, freeze]
			tests.check(skill.price == 660, "A 20% self buff for three uses plus two cancelled actions costs 60 + 600")
			buff.target = SkillEffectData.Target.ALL_ALLIES
			tests.check(skill.price == 720, "The same buff for the whole party costs 120 + 600 regardless of live ally count")
			freeze.target = SkillEffectData.Target.ALL_OPPONENTS
			tests.check(skill.price == 1920, "Two skips for every opponent cost 1800, plus 120 for the party buff")
			var shield: SkillEffectData = SkillEffectData.new()
			shield.kind = SkillEffectData.Kind.SHIELD
			shield.target = SkillEffectData.Target.SELF
			shield.shield_hp = 8
			var cleanse: SkillEffectData = SkillEffectData.new()
			cleanse.kind = SkillEffectData.Kind.CLEANSE
			cleanse.target = SkillEffectData.Target.ALL_ALLIES
			skill.effects = [shield, cleanse]
			tests.check(skill.price == 400, "Eight shield HP and one party cleanse cost 200 + 200")
		)

		await tests.it("charges stronger pet attacks and empowerment without a rarity markup", func() -> void:
			var hit: SkillEffectData = SkillEffectData.new()
			hit.damage_multiplier = 1.0
			var attack: SkillData = SkillData.new()
			attack.effects = [hit]
			var actor: EnemyData = EnemyData.new()
			actor.skills = [attack]
			var strength: SkillEffectData = SkillEffectData.new()
			strength.kind = SkillEffectData.Kind.MODIFY_STAT
			strength.target = SkillEffectData.Target.PET
			strength.modified_stat = Constants.CombatStat.STRENGTH
			strength.modifier_sign = 1
			strength.stat_change_fraction = 0.5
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
			stronger_hit.damage_multiplier = 3.0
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
			tests.check(skill.price == 500 and actor.skills[0].effects[0].damage_multiplier == 1.0,
				"A higher rarity changes neither price nor the weaker form's shared effect")
			stronger_hit.damage_multiplier = 3.1
			tests.check(skill.price == 510, "A stronger pet attack immediately raises the purchase cost")
			stronger_hit.duration = -1
			tests.check(skill.price == -1, "An unpriced pet attack makes the complete summon unpriced, not a free upgrade")
		)

		await tests.it("derives damage multipliers from authored effects", func() -> void:
			var effect: SkillEffectData = SkillEffectData.new()
			effect.damage_multiplier = 1.2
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
			effect.damage_multiplier = 2.0
			parameters = SkillText.parameters(skill, 5, stats)
			tests.check(parameters[0].value == "×2" and parameters[0].meaning.contains("Сила ×2 = 10"),
				"Whole multipliers and displayed results do not contain a redundant decimal zero")
			effect.damage_type = SkillEffectData.DamageType.MAGICAL
			effect.damage_multiplier = 0.8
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
			effect.damage_multiplier = 0.3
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
			effect.damage_multiplier = 0.4
			effect.duration = 2
			parameters = SkillText.parameters(skill, 5, stats)
			tests.check(parameters.size() == 1 and parameters[0].value == "×0.4" and parameters[0].meaning.contains("Отражение")
				and parameters[0].icon == SkillText.stat_icon(Constants.CombatStat.MAGIC)
				and parameters[0].duration_value == "2" and parameters[0].duration_metric == "charges",
				"Reflection shows its damage multiplier separately from its response charges")
			effect.kind = SkillEffectData.Kind.HEAL
			effect.target = SkillEffectData.Target.SELF
			effect.heal_fraction = 0.2
			parameters = SkillText.parameters(skill, 5, stats)
			tests.check(parameters[0].value == "20%"
				and parameters[0].details.contains("недостающего здоровья"),
				"Healing details reveal only the recipient-maximum percentage without promising overhealing")
			effect.heal_fraction = 1.0
			tests.check(SkillText.parameters(skill)[0].value == "100%",
				"Full healing uses the same percentage rule as every other heal")
		)

		await tests.it("distinguishes damage elements by their symbols", func() -> void:
			var effect: SkillEffectData = SkillEffectData.new()
			effect.id = "fixture_damage_symbol"
			effect.display_name = "Урон"
			effect.damage_multiplier = 0.6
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
				tests.check(parameter.effect_icon == symbols[symbol]
					and parameter.icon == preload("res://assets/battle/icons/stats/intelligence.png")
					and parameter.formula == "×0.6 = 5" and result.damage == [1] and skill.price == 60,
					"A damage symbol changes only presentation, not the intellect source, magic defense or price: " + str(symbol))
			effect.damage_symbol = Constants.DamageSymbol.WATER
			effect.damage_type = SkillEffectData.DamageType.PHYSICAL
			var physical: Dictionary = SkillText.parameters(skill, 17, stats)[0]
			tests.check(physical.effect_icon == symbols[Constants.DamageSymbol.WATER]
				and physical.icon == preload("res://assets/battle/icons/stats/strength.png")
				and physical.formula == "×0.6 = 10"
				and BattleBalance.apply(skill, caster, [target], 0, 1).damage == [1],
				"The same water symbol can show a strength calculation without changing which defense applies")
			tests.check(SkillText.stat_name(Constants.CombatStat.MAGIC) == "Интеллект"
				and Constants.STAT_NAMES[Constants.STAT_IDS.find("magic")] == "Интеллект",
				"The stable magic field is presented as intellect in stat names and equipment")
		)

		await tests.it("describes player skills from their actual effects", func() -> void:
			var shield: SkillEffectData = SkillEffectData.new()
			shield.kind = SkillEffectData.Kind.SHIELD
			shield.target = SkillEffectData.Target.SELF
			shield.shield_hp = 1
			var summon: SkillEffectData = SkillEffectData.new()
			summon.kind = SkillEffectData.Kind.SUMMON
			summon.target = SkillEffectData.Target.SELF
			var poison: SkillEffectData = SkillEffectData.new()
			poison.kind = SkillEffectData.Kind.POISON
			poison.display_name = "Яд"
			poison.damage_multiplier = 0.3
			poison.duration = 2
			var pet: PetData = PetData.new()
			pet.display_name = "Росток"
			var skill: SkillData = SkillData.new()
			skill.pet = pet
			skill.description = "Росток заботится о раненых союзниках."
			skill.effects = [shield, summon, poison]
			var parameters: Array[Dictionary] = SkillText.parameters(skill, 5)
			tests.check(parameters[0].effect_icon == SkillText.EFFECT_ICONS[SkillEffectData.Kind.SHIELD]
				and parameters[0].icon == null and parameters[0].formula == "1 HP"
				and parameters[0].details.contains("остаток снимает здоровье"),
				"The shield entry presents an HP capacity and explains that excess damage reaches health")
			tests.check(parameters[1].effect_icon == SkillText.EFFECT_ICONS[SkillEffectData.Kind.SUMMON]
				and parameters[1].icon == null
				and parameters[1].details == skill.description,
				"Summoning uses the authored pet description instead of inserting mechanical rules")
			var text: String = SkillText.behavior(skill) + "\n" + SkillText.facts(skill, 5)
			for technical_note: String in ["до защиты", "округлен", "гибели", "теряются", "пропадают", "Повторный призыв", "3-й формы", "бюджет", "тиков"]:
				tests.check(not text.contains(technical_note), "Player-facing descriptions and tooltips omit technical notes: " + technical_note)
			poison.duration = 1
			tests.check(SkillText.parameters(skill)[2].details.ends_with("Действует 1 ход."), "A one-turn duration reads naturally")
			poison.duration = 5
			tests.check(SkillText.parameters(skill)[2].details.ends_with("Действует 5 ходов."), "A five-turn duration reads naturally")
		)

		await tests.it("describes enemy skills from their actual effects", func() -> void:
			var hit: SkillEffectData = SkillEffectData.new()
			hit.damage_multiplier = 1.2
			var weakness: SkillEffectData = SkillEffectData.new()
			weakness.kind = SkillEffectData.Kind.MODIFY_STAT
			weakness.modified_stat = Constants.CombatStat.STRENGTH
			weakness.stat_change_fraction = 0.3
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
			var summon: SkillEffectData = SkillEffectData.new()
			summon.kind = SkillEffectData.Kind.SUMMON
			summon.target = SkillEffectData.Target.SELF
			var skeleton: EnemyData = EnemyData.new()
			skeleton.display_name = "Скелет"
			var zombie: EnemyData = EnemyData.new()
			zombie.display_name = "Зомби"
			skill.effects = [summon]
			skill.enemy_summon = EnemySummonData.new()
			skill.enemy_summon.variants = [skeleton, zombie]
			enemy = SkillText.parameters(skill, 9, {}, true)
			tests.check(enemy[0].title == "Призыв союзников" and enemy[0].value == "1"
				and enemy[0].details == "Призывает до 1 союзника на свободные места: Скелет, Зомби. Живых бойцов не заменяет."
				and enemy[0].metric == "allies",
				"An enemy summon describes its default single-helper count without requiring player pet data")
			skill.enemy_summon.count = 2
			enemy = SkillText.parameters(skill, 9, {}, true)
			tests.check(enemy[0].value == "2"
				and enemy[0].details == "Призывает до 2 союзников на свободные места: Скелет, Зомби. Живых бойцов не заменяет.",
				"The same presentation explains a fixed-count summon from its data")
			skill.enemy_summon.count = 0
			enemy = SkillText.parameters(skill, 9, {}, true)
			tests.check(enemy[0].value == "0" and enemy[0].details.begins_with("Призывает до 0 союзников"),
				"A zero count is displayed literally rather than as an unlimited summon")
		)

		await tests.it("matches modifier icons and wording to their recipients", func() -> void:
			var effect: SkillEffectData = SkillEffectData.new()
			effect.kind = SkillEffectData.Kind.MODIFY_STAT
			effect.modified_stat = Constants.CombatStat.PHYSICAL_DEFENSE
			effect.modifier_sign = -1
			effect.stat_change_fraction = 0.3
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

		await tests.it("formats whole stats without fractional noise", func() -> void:
			tests.check(SkillText.stat_number(5.0) == "5" and SkillText.stat_number(0.0) == "0",
				"Whole player stats display as 5 and 0, never as 5.0 and 0.0")
			tests.check(SkillText.stat_number(5.4) == "5" and SkillText.stat_number(5.5) == "6",
				"The stat display rounds to whole values without changing the precision of combat calculations")
		)

	)
	await tests.finish()
