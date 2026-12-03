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
		await tests.it("starts with a free attack and ultimate and charges both through correct answers", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50), StoryBattle.enemy(50), StoryBattle.enemy(50)])
			await story.open_map()
			await story.play_level("forest_nouns")
			var card: BattleSkillCard = story.skill_card("ultimate")
			var attack: BattleSkillCard = story.skill_card("attack")
			tests.check(PD.player.money == 0 and PD.player.skill_slot("ultimate").skill == DR.skills["warrior_sweeping_strike"]
				and PD.player.skill_slot("attack").skill == DR.skills["warrior_power_strike"]
				and PD.campaign.owned_skill_ids == ["warrior_strike", "warrior_power_strike", "warrior_sweeping_strike"]
				and card.is_visible_in_tree() and card.disabled and attack.is_visible_in_tree() and attack.disabled,
				"The new panda receives and equips one attack and one ultimate for free, with both uncharged cards visible")
			await story.capture("free-starter-skill-cards")
			for answer: int in 3:
				await story.answer()
			tests.check(not attack.disabled and card.disabled and story.battle.enemy_health.slice(0, 3) == [35, 50, 50],
				"Three correct answers charge the starter attack while the ultimate still needs two more")
			await story.use_skill("attack")
			tests.check(story.battle.enemy_health.slice(0, 3) == [25, 50, 50]
				and story.battle.charges[attack.slot] == 0 and attack.disabled
				and story.battle.turns == 3 and PD.player.money == 0,
				"The starter attack deals ten physical damage to one enemy and spends only its charge, not coins or an answer")
			for answer: int in 2:
				await story.answer()
			tests.check(not card.disabled and story.battle.enemy_health.slice(0, 3) == [15, 50, 50],
				"Five consecutive real answers charge the starter ultimate without buying or unlocking anything")
			await story.use_skill("ultimate")
			tests.check(story.battle.enemy_health.slice(0, 3) == [11, 46, 46]
				and story.battle.charges[card.slot] == 0 and card.disabled
				and story.battle.turns == 5 and PD.player.money == 0,
				"The free ultimate deals one four-damage physical hit to each enemy, spends its charge and does not answer or spend coins")
			var state: BattleSimulationState = story.battle.simulation.snapshot()
			tests.check(state.player.statuses.is_empty() and state.enemies.slice(0, 3).all(
				func(enemy: BattleCombatantState) -> bool: return enemy.statuses.is_empty()),
				"The simple starter adds no bleeding, poison, buffs or other status effects")
			await story.capture("free-starter-ultimate")
		)

		await tests.it("uses an owned attack chosen in the shop in the next battle", func() -> void:
			PD.campaign.owned_skill_ids.append("mage_lightning")
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50)])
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
			for answer: int in 3:
				await story.answer()
			await story.use_skill("attack")
			tests.check(story.battle.enemy_health[0] == 25 and story.battle.turns == 3
				and story.last_result.events.any(func(event: BattleSimulationResult.Event) -> bool:
					return (event is BattleSimulationResult.SkillUsed
						and (event as BattleSimulationResult.SkillUsed).skill == DR.skills["mage_lightning"])),
				"The chosen attack charges from real answers and deals its ten damage without answering another question")
		)

		await tests.it("buys a zonal ordinary attack without replacing other skills", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50)])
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
			tests.check(loadout.skill_catalog.entry_ids().size() == 8
				and loadout.skill_catalog.get_child_count() == 4
				and PD.campaign.owned_skill_ids == ["warrior_strike", "warrior_power_strike", "warrior_sweeping_strike"]
				and loadout.skill_catalog.has_entry("mage_orbital_pulse")
				and loadout.skill_catalog.has_entry("demon_zoo_abyss_seal")
				and not loadout.skill_catalog.has_entry("warrior_sweeping_strike")
				and not loadout.skill_catalog.has_entry("warrior_root_tap")
				and not PD.campaign.owned_skill_ids.has("mage_magic_bolt"),
				"The profile sees seven ordinary rewards across four rarity tiers, without its starter ultimate leaking into the ordinary-attack catalog")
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
				and PD.player.skill_slot("attack").skill == DR.skills["warrior_power_strike"]
				and PD.player.skill_slot("support").skill == null
				and PD.player.skill_slot("ultimate").skill == DR.skills["warrior_sweeping_strike"]
				and PD.player.skill_slot("tactic").skill == null
				and PD.campaign.owned_skill_ids.has("warrior_strike")
				and PD.campaign.owned_skill_ids.size() == 4,
				"Buying the ordinary attack equips only its slot, keeps the starter attack and ultimate and leaves support and pet empty")
			await story.close_shop()
			await story.play_level("forest_nouns")
			await story.answer()
			tests.check(story.last_result.events.any(func(event: BattleSimulationResult.Event) -> bool:
				return (event is BattleSimulationResult.SkillUsed
					and (event as BattleSimulationResult.SkillUsed).source_slot == Constants.BATTLE_PLAYER_SLOT
					and (event as BattleSimulationResult.SkillUsed).skill == DR.skills["mage_spark_bolt"])),
				"One correct answer immediately uses the purchased ordinary attack without charging a skill card first")
		)

		await tests.it("buys a replacement reward summon while keeping an archived purchase and grows it in battle", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(500)])
			PD.campaign.owned_skill_ids.append("demon_zoo_mimic_fangs")
			PD.player.skill_slot("attack").skill = DR.skills["demon_zoo_mimic_fangs"]
			PD.campaign.level_ratings["demon_zoo_verbs"] = Constants.LevelState.GOLD
			PD.player.money = 1000
			story.refresh_player()
			var saved: Dictionary = PD.serialize()
			PD.restore(saved)
			tests.check(PD.player.money == 1000 and PD.campaign.owned_skill_ids.has("demon_zoo_mimic_fangs")
				and PD.player.skill_slot("attack").skill == DR.skills["demon_zoo_mimic_fangs"]
				and PD.campaign.is_content_unlocked(DR.skills["demon_zoo_cthulhu"])
				and not PD.campaign.owned_skill_ids.has("demon_zoo_cthulhu"),
				"Restoring a previous purchase keeps the old paid attack and opens the new trophy reward only for purchase")
			await story.open_map()
			var loadout: SkillLoadout = await story.open_skill_shop("tactic")
			await story.select_skill(loadout, "Ктулёнок")
			tests.check(loadout.skill_action.text == "Купить за 500" and not loadout.skill_action.disabled,
				"The demon zoo's third trophy opens its epic summon at the computed price")
			await story.capture("cthulhu-summon-shop")
			await story.apply_skill(loadout)
			tests.check(PD.player.money == 500 and PD.campaign.owned_skill_ids.has("demon_zoo_mimic_fangs")
				and PD.campaign.owned_skill_ids.has("demon_zoo_cthulhu")
				and PD.player.skill_slot("attack").skill.id == "demon_zoo_mimic_fangs"
				and PD.player.skill_slot("tactic").skill.id == "demon_zoo_cthulhu",
				"Buying the pet charges once and assigns only its own slot without losing the archived purchase")
			await story.close_shop()
			await story.play_level("forest_nouns")
			var heights: Array[float] = [80.0, 140.0, 200.0]
			for form: int in 3:
				for answer: int in 4:
					await story.answer()
				await story.use_skill("tactic")
				var rig: IllustratedRig = story.battle.pet_visual.visual.get_child(0) as IllustratedRig
				tests.check(story.battle.pet.form == form
					and is_equal_approx(rig.artwork.scale.y * rig.artwork.texture.get_height(), heights[form])
					and is_equal_approx(rig.artwork.position.y, -heights[form]),
					"Real charged summon playback presents form %d at its fixed height and unchanged ground" % (form + 1))
				await story.capture("cthulhu-form-%d" % (form + 1))
			tests.check(story.battle.pet.data.display_name == "Хранитель бездны"
				and story.battle.simulation.snapshot().enemies[0].modifier_turns(Constants.CombatStat.MAGIC_DEFENSE, -1) == 4,
				"The evolved pet performs its real whisper and leaves the paid four-hit magical exposure on the enemy")
		)
	)
	await tests.finish()
