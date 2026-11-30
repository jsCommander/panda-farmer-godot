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
	await tests.describe("Skill loadout", func() -> void:
		await tests.it("starts with a free simple ultimate and uses it after five correct answers", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50), StoryBattle.enemy(50), StoryBattle.enemy(50)], 0)
			await story.open_map()
			await story.play_level("forest_nouns")
			var card: BattleSkillCard = story.skill_card("ultimate")
			tests.check(PD.player.money == 0 and PD.player.skill_slot("ultimate").skill == DR.skills["warrior_sweeping_strike"]
				and PD.campaign.owned_skill_ids == ["warrior_strike", "warrior_sweeping_strike"]
				and card.is_visible_in_tree() and card.disabled,
				"The new panda receives and equips the simple ultimate for free, with an uncharged visible card")
			for answer: int in 5:
				await story.answer()
			tests.check(not card.disabled and story.battle.enemy_health.slice(0, 3) == [25, 50, 50],
				"Five consecutive real answers charge the starter ultimate without buying or unlocking anything")
			await story.use_skill("ultimate")
			tests.check(story.battle.enemy_health.slice(0, 3) == [21, 46, 46]
				and story.battle.charges[card.slot] == 0 and card.disabled
				and story.battle.turns == 5 and PD.player.money == 0,
				"The free ultimate deals one four-damage physical hit to each enemy, spends its charge and does not answer or spend coins")
			var state: BattleSimulationState = story.battle.simulation.snapshot()
			tests.check(state.player.statuses.is_empty() and state.enemies.slice(0, 3).all(
				func(enemy: BattleCombatantState) -> bool: return enemy.statuses.is_empty()),
				"The simple starter adds no bleeding, poison, buffs or other status effects")
			await story.capture("free-starter-ultimate")
		)

		await tests.it("earns and buys the first support before using it in the next lesson", func() -> void:
			PD.campaign.level_ratings["forest_nouns"] = Constants.LevelState.COMPLETED
			story.prepare_single_wave("forest_adjectives", [StoryBattle.enemy(5)], 200)
			story.prepare_single_wave("forest_verbs", [StoryBattle.enemy(50)], 0)
			story.refresh_player()
			await story.open_map()
			await story.play_level("forest_adjectives")
			tests.check(PD.campaign.owned_skill_ids == ["warrior_strike", "warrior_sweeping_strike"]
				and PD.player.skill_slot("support").skill == null
				and story.battle_ui.skill_hand.cards.filter(func(card: BattleSkillCard) -> bool: return card.is_visible_in_tree()).size() == 1,
				"Before earning support the panda has its ordinary strike and starter ultimate, but no free support card")
			await story.capture("starter-loadout")
			await story.answer()
			tests.check(PD.campaign.level_ratings["forest_adjectives"] == Constants.LevelState.GOLD
				and PD.campaign.is_content_unlocked(DR.skills["common_heal"])
				and not PD.campaign.owned_skill_ids.has("common_heal") and PD.player.money == 201,
				"Gold in the second forest lesson opens healing for purchase and credits coins without giving the skill")
			await story.return_to_map()
			var loadout: SkillLoadout = await story.open_skill_shop("support")
			await story.select_skill(loadout, "Лечение")
			tests.check(loadout.skill_action.text == "Купить за 200" and not loadout.skill_action.disabled,
				"The earned first support displays its calculated 200-coin price")
			await story.apply_skill(loadout)
			tests.check(PD.player.money == 1 and PD.campaign.owned_skill_ids.size() == 3
				and PD.player.skill_slot("support").skill == DR.skills["common_heal"]
				and PD.player.skill_slot("attack").skill == null and PD.player.skill_slot("ultimate").skill == DR.skills["warrior_sweeping_strike"]
				and PD.player.skill_slot("tactic").skill == null,
				"Buying healing fills only support, preserves the starter ultimate and leaves attack and pet empty")
			await story.capture("first-support-purchased")
			await story.close_shop()
			await story.play_level("forest_verbs")
			for mistake: int in 3:
				await story.answer(false)
			await story.use_skill("support")
			tests.check(story.battle.player_health == 3 and story.battle.turns == 3
				and story.battle.skill_slots[story.skill_card("support").slot].skill == DR.skills["common_heal"],
				"The purchased support charges from three real mistakes and heals one of five HP without answering")
			await story.capture("first-support-in-battle")
		)

		await tests.it("upgrades the starter ultimate after the third lesson and uses it before the first boss", func() -> void:
			story.prepare_single_wave("forest_verbs", [StoryBattle.enemy(5)], 0)
			story.prepare_single_wave("forest_math", [StoryBattle.enemy(120)], 0)
			story.prepare_profile(391, {"forest_nouns": Constants.LevelState.COMPLETED,
				"forest_adjectives": Constants.LevelState.COMPLETED})
			await story.open_map()
			await story.play_level("forest_verbs")
			tests.check(PD.player.skill_slot("ultimate").skill == DR.skills["warrior_sweeping_strike"]
				and not PD.campaign.owned_skill_ids.has("warrior_blade_whirlwind"),
				"Before the third trophy the panda has its simple starter, not the upgraded ultimate")
			await story.answer()
			tests.check(PD.campaign.level_ratings["forest_verbs"] == Constants.LevelState.GOLD
				and PD.campaign.is_content_unlocked(DR.skills["warrior_blade_whirlwind"])
				and PD.player.money == 392 and story.result_dialog().reward.reward_name.text == "Вихрь клинков",
				"Gold in lesson three opens the named 392-coin ultimate while the first boss is still locked")
			await story.capture("third-lesson-ultimate-unlock")
			await story.return_to_map()
			var loadout: SkillLoadout = await story.open_skill_shop("ultimate")
			await story.select_skill(loadout, "Вихрь клинков")
			tests.check(loadout.skill_action.text == "Купить за 392" and not loadout.skill_action.disabled,
				"The early ultimate uses its actual effect price instead of its thousand-point rarity limit")
			await story.apply_skill(loadout)
			tests.check(PD.player.money == 0 and PD.campaign.owned_skill_ids.count("warrior_blade_whirlwind") == 1
				and PD.player.skill_slot("ultimate").skill == DR.skills["warrior_blade_whirlwind"]
				and PD.campaign.owned_skill_ids.has("warrior_sweeping_strike"),
				"Buying the upgraded ultimate spends the exact price once, replaces its slot and keeps ownership of the free starter")
			await story.close_shop()
			await story.play_level("forest_math")
			for answer: int in 10:
				await story.answer()
			tests.check(not story.skill_card("ultimate").disabled and story.battle.enemy_health[0] == 70,
				"Ten real correct answers charge the early ultimate during a forest lesson")
			await story.use_skill("ultimate")
			tests.check(story.battle.enemy_health[0] == 66 and story.battle.charges[story.skill_card("ultimate").slot] == 0
				and story.battle.simulation.snapshot().enemies[0].status_turns(SkillEffectData.Kind.POISON) == 2
				and PD.campaign.level_state("forest_boss") == Constants.LevelState.LOCKED,
				"Before reaching the boss, the paid ultimate deals its physical hit, applies two bleeding ticks and spends its charge")
			await story.capture("early-ultimate-in-forest")
		)

		await tests.it("uses an owned attack chosen in the shop in the next battle", func() -> void:
			PD.campaign.owned_skill_ids.append("mage_lightning")
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50)], 0)
			await story.open_map()
			var loadout: SkillLoadout = await story.open_skill_shop("attack")
			await story.select_skill(loadout, "Молния")
			await story.apply_skill(loadout)
			tests.check(PD.player.skill_slot("attack").skill.id == "mage_lightning" and PD.player.money == 0,
				"An owned attack is assigned without payment")
			await story.close_shop()
			await story.play_level("forest_nouns")
			tests.check(story.skill_card("attack").skill_icon.texture == DR.skills["mage_lightning"].icon_texture,
				"The next battle offers the attack chosen through the shop")
		)

		await tests.it("buys a zonal ordinary attack without replacing other skills", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50)], 0)
			PD.campaign.level_ratings["robots_math"] = Constants.LevelState.GOLD
			PD.player.money = 100
			story.refresh_player()
			await story.open_map()
			await story.open_shop()
			var tabs: TabContainer = story.shop.tabs
			var tab_bar: TabBar = tabs.get_tab_bar()
			await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
			var loadout: SkillLoadout = story.shop.loadout
			await story.click(loadout.ordinary_button)
			await story.select_skill(loadout, "Искровой импульс")
			tests.check(loadout.skill_catalog.entry_ids().size() == 7
				and loadout.skill_catalog.get_child_count() == 3 and PD.campaign.owned_skill_ids == ["warrior_strike", "warrior_sweeping_strike"]
				and loadout.skill_catalog.has_entry("mage_orbital_pulse")
				and not loadout.skill_catalog.has_entry("warrior_root_tap")
				and not PD.campaign.owned_skill_ids.has("mage_magic_bolt"),
				"The profile sees six ordinary rewards across three rarity tiers, without its starter ultimate leaking into the ordinary-attack catalog")
			var damage: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
			var guard: SkillEffectRow = loadout.skill_stats.get_child(1) as SkillEffectRow
			tests.check(loadout.skill_action.text == "Купить за 100" and not loadout.skill_action.disabled
				and not PD.campaign.owned_skill_ids.has("mage_spark_bolt"),
				"The robot math trophy opens the first ordinary attack alternative for purchase, not free ownership")
			tests.check(loadout.skill_icon.texture == preload("res://assets/battle/icons/skills/cards/robots/mage_spark_bolt.png")
				and loadout.skill_icon.texture != damage.effect_icon.texture
				and loadout.skill_icon.texture != damage.formula.icon.texture
				and loadout.skill_icon.texture != guard.effect_icon.texture
				and loadout.skill_icon.texture != guard.formula.icon.texture,
				"The ordinary reward has its own illustration distinct from damage, debuff and source-stat symbols")
			await story.apply_skill(loadout)
			tests.check(PD.player.money == 0 and PD.campaign.owned_skill_ids.count("mage_spark_bolt") == 1
				and PD.player.skill_slot("basic_attack").skill == DR.skills["mage_spark_bolt"]
				and PD.player.skill_slot("attack").skill == null
				and PD.player.skill_slot("support").skill == null
				and PD.player.skill_slot("ultimate").skill == DR.skills["warrior_sweeping_strike"]
				and PD.player.skill_slot("tactic").skill == null
				and PD.campaign.owned_skill_ids.has("warrior_strike")
				and PD.campaign.owned_skill_ids.size() == 3,
				"Buying the ordinary attack equips only its slot, keeps both starters and leaves attack, support and pet empty")
			await story.close_shop()
			await story.play_level("forest_nouns")
			await story.answer()
			tests.check(story.last_result.events.any(func(event: BattleSimulationResult.Event) -> bool:
				return (event is BattleSimulationResult.SkillUsed
					and (event as BattleSimulationResult.SkillUsed).source_slot == Constants.BATTLE_PLAYER_SLOT
					and (event as BattleSimulationResult.SkillUsed).skill == DR.skills["mage_spark_bolt"])),
				"One correct answer immediately uses the purchased ordinary attack without charging a skill card first")
		)

	)
	await tests.finish()
