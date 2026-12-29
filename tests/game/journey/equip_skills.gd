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
	await tests.describe("Skill loadout", func() -> void:
		await tests.it("starts with ten HP and free twenty-percent healing", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50, 3)])
			await story.open_map()
			await story.play_level("forest_nouns")
			var support: BattleSkillCard = story.skill_card("support")
			tests.check(story.battle.player_health == 10 and story.battle_ui.panda_data.health == 10
				and PD.player.money == 0 and PD.player.skill_slot("support").skill == DR.skill_by_id("common_heal")
				and PD.campaign.owned_skill_ids.has("common_heal") and support.is_visible_in_tree() and support.disabled,
				"A fresh profile enters its first lesson with ten HP and an equipped, free but uncharged healing card")
			story.capture("starter-health-and-healing")
			for mistake: int in 3:
				await story.answer(false)
			tests.check(story.battle.player_health == 1 and not support.disabled,
				"Three three-damage mistakes leave the panda alive at one HP and ready its starting support")
			var question: LearningQuestion = story.battle.question
			await story.use_skill("support")
			tests.check(story.battle.player_health == 3 and story.battle_ui.panda_data.health == 3
				and story.battle.charges[support.slot] == 0 and support.disabled
				and story.battle.question == question and story.battle.turns == 3 and PD.player.money == 0,
				"The starter restores two of ten maximum HP, spends only its charge and leaves the current question and wallet unchanged")
			story.capture("starter-heal-restores-two-hp")
			await story.answer(false)
			tests.check(story.battle.player_health == 0 and story.battle.state == Constants.BattleState.DEFEAT,
				"Two restored HP do not prevent a lethal three-damage mistake at three HP")
		)

		await tests.it("offers starter healing for free without replacing an old empty support assignment", func() -> void:
			var saved: Dictionary = PD.serialize()
			saved.campaign.owned_skill_ids.erase("common_heal")
			saved.campaign.unlocked_skill_ids.erase("common_heal")
			for assignment: Dictionary in saved.player.skill_slots:
				if assignment.slot_id == "support":
					assignment.skill_id = ""
			PD.restore(saved)
			tests.check(PD.player.skill_slot("support").skill == null and PD.campaign.owned_skill_ids.has("common_heal")
				and PD.player.money == 0 and PD.effective_stats.max_health == 10,
				"An old profile receives the new base health and free starter ownership without overwriting an explicitly empty support slot")
			await story.open_map()
			var loadout: SkillLoadout = await story.open_skill_shop("support")
			await story.select_skill(loadout, DR.skill_by_id("common_heal").display_name)
			var healing: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
			tests.check(loadout.skill_action.text == "Назначить" and not loadout.skill_action.disabled
				and healing.formula.parameter_value.text == "20%"
				and healing.get_global_rect().encloses(healing.formula.get_global_rect())
				and healing.get_global_rect().encloses(healing.description.get_global_rect()),
				"The shop clearly shows only the healing percentage and offers assignment without a price or trophy requirement")
			story.capture("starter-heal-details")
			await story.apply_skill(loadout)
			tests.check(PD.player.skill_slot("support").skill == DR.skill_by_id("common_heal") and PD.player.money == 0,
				"An existing player can equip the starter heal without paying or replaying a lesson")
		)

		await tests.it("earns a support alternative without losing the free starting heal", func() -> void:
			var reward: SkillData = DR.level_by_id("forest_adjectives").reward as SkillData
			story.prepare_single_wave("forest_adjectives", [StoryBattle.enemy(5)])
			story.prepare_profile(reward.price, {"forest_nouns": Constants.LevelState.COMPLETED})
			tests.check(not PD.campaign.is_content_unlocked(reward) and not PD.campaign.owned_skill_ids.has(reward.id)
				and PD.player.skill_slot("support").skill != reward,
				"The first support reward is a locked alternative, not the already owned starting heal")
			await story.open_map()
			await story.play_level("forest_adjectives")
			await story.answer()
			var result: BattleResultDialog = story.result_dialog()
			await story.until(func() -> bool: return result.reward.artwork.material == null,
				"The new support illustration is revealed after the victory sequence")
			tests.check(result.reward.reward_name.text == reward.display_name
				and result.reward.artwork.texture == reward.icon_texture and result.reward.artwork.material == null
				and PD.campaign.is_content_unlocked(reward) and not PD.campaign.owned_skill_ids.has(reward.id),
				"Gold reveals the new support and its own illustration without granting free ownership")
			story.capture("forest-support-reward")
			await story.return_to_map()
			await story.select_level("forest_adjectives")
			var preview: LevelReward = story.map_ui.level_card.rewards.get_child(0) as LevelReward
			tests.check(preview.reward_name.text == reward.display_name and preview.artwork.texture == reward.icon_texture,
				"The completed lesson previews the same new support reward on the map")
			story.capture("forest-support-map")
			await story.click(story.map_ui.level_card.close_button)
			var loadout: SkillLoadout = await story.open_skill_shop("support")
			await story.select_skill(loadout, reward.display_name)
			var shield: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
			tests.check(loadout.skill_action.text == "Купить за %d" % reward.price and not loadout.skill_action.disabled
				and loadout.skill_icon.texture == reward.icon_texture
				and shield.formula.parameter_value.text == "%d HP" % reward.effects[0].shield_hp
				and shield.get_global_rect().encloses(shield.formula.get_global_rect())
				and shield.get_global_rect().encloses(shield.description.get_global_rect()),
				"The unlocked shield presents a readable HP capacity, its own art and a real purchase price")
			story.capture("forest-ward-details")
			var money: int = PD.player.money
			await story.apply_skill(loadout)
			tests.check(PD.player.money == money - reward.price and PD.campaign.owned_skill_ids.has(reward.id)
				and PD.player.skill_slot("support").skill == reward and PD.campaign.owned_skill_ids.has("common_heal"),
				"Buying the shield equips it and charges its price without removing free healing ownership")
			await story.select_skill(loadout, DR.skill_by_id("common_heal").display_name)
			tests.check(loadout.skill_action.text == "Назначить" and not loadout.skill_action.disabled,
				"The starting heal remains a free alternative after buying the shield")
			await story.apply_skill(loadout)
			tests.check(PD.player.skill_slot("support").skill == DR.skill_by_id("common_heal")
				and PD.player.money == money - reward.price and PD.campaign.owned_skill_ids.has(reward.id),
				"Switching back to the heal costs nothing and keeps the purchased shield")
		)

		await tests.it("starts with a free attack and ultimate and charges both through correct answers", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50), StoryBattle.enemy(50), StoryBattle.enemy(50)])
			await story.open_map()
			await story.play_level("forest_nouns")
			var card: BattleSkillCard = story.skill_card("ultimate")
			var attack: BattleSkillCard = story.skill_card("attack")
			tests.check(PD.player.money == 0 and PD.player.skill_slot("ultimate").skill == DR.skill_by_id("warrior_sweeping_strike")
				and PD.player.skill_slot("attack").skill == DR.skill_by_id("warrior_power_strike")
				and PD.campaign.owned_skill_ids.has(PD.player.skill_slot("attack").skill.id)
				and PD.campaign.owned_skill_ids.has(PD.player.skill_slot("ultimate").skill.id)
				and card.is_visible_in_tree() and card.disabled and attack.is_visible_in_tree() and attack.disabled,
				"The new panda receives and equips one attack and one ultimate for free, with both uncharged cards visible")
			story.capture("free-starter-skill-cards")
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
			tests.check(story.battle.enemy_health.slice(0, 3) == [9, 44, 44]
				and story.battle.charges[card.slot] == 0 and card.disabled
				and story.battle.turns == 5 and PD.player.money == 0,
				"The free ultimate deals one six-damage physical hit to each enemy, spends its charge and does not answer or spend coins")
			var state: BattleSimulationState = story.battle.simulation.snapshot()
			tests.check(state.player.statuses.is_empty() and state.enemies.slice(0, 3).all(
				func(enemy: BattleCombatantState) -> bool: return enemy.statuses.is_empty()),
				"The simple starter adds no bleeding, poison, buffs or other status effects")
			story.capture("free-starter-ultimate")
		)

		await tests.it("uses an owned attack chosen in the shop in the next battle", func() -> void:
			var skill: SkillData = StorySkills.lightning()
			story.prepare_skill(skill)
			PD.campaign.owned_skill_ids.append(skill.id)
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50)])
			await story.open_map()
			var loadout: SkillLoadout = await story.open_skill_shop("attack")
			await story.select_skill(loadout, skill.display_name)
			await story.apply_skill(loadout)
			tests.check(PD.player.skill_slot("attack").skill == skill and PD.player.money == 0,
				"An owned attack is assigned without payment")
			await story.close_shop()
			await story.play_level("forest_nouns")
			tests.check(story.skill_card("attack").skill_icon.texture == skill.icon_texture,
				"The next battle offers the attack chosen through the shop")
			for answer: int in 3:
				await story.answer()
			await story.use_skill("attack")
			tests.check(story.battle.enemy_health[0] == 25 and story.battle.turns == 3
				and story.last_result.events.any(func(event: BattleSimulationResult.Event) -> bool:
					return (event is BattleSimulationResult.SkillUsed
						and (event as BattleSimulationResult.SkillUsed).skill == skill)),
				"The chosen attack charges from real answers and deals its ten damage without answering another question")
		)

		await tests.it("earns a mass magic ultimate for purchase in the Assembly Shop", func() -> void:
			var discharge: SkillData = DR.skill_by_id("robots_chain_discharge")
			var ratings: Dictionary[String, Constants.LevelState] = {
				"robots_nouns": Constants.LevelState.COMPLETED,
				"robots_adjectives": Constants.LevelState.COMPLETED,
			}
			for zone: ZoneData in PD.campaign.zones:
				if zone.id == "robots":
					break
				for level: CampaignLevelData in zone.levels:
					ratings[level.id] = Constants.LevelState.COMPLETED
			story.prepare_profile(discharge.price, ratings)
			tests.check(not PD.campaign.is_content_unlocked(discharge), "Entering the Factory does not open the ultimate")
			story.prepare_single_wave("robots_verbs", [StoryBattle.enemy(1)])
			story.prepare_single_wave("robots_math", [StoryBattle.enemy(200), StoryBattle.enemy(200)])
			await story.open_map()
			await story.play_level("robots_verbs")
			await story.answer()
			var result: BattleResultDialog = story.result_dialog()
			if not tests.check(result != null and PD.campaign.level_ratings["robots_verbs"] == Constants.LevelState.GOLD,
					"Winning the Assembly Shop with a correct answer earns its trophy"):
				return
			await story.return_to_map()
			var loadout: SkillLoadout = await story.open_skill_shop("ultimate")
			await story.select_skill(loadout, discharge.display_name)
			tests.check(not loadout.skill_action.disabled and not PD.campaign.owned_skill_ids.has(discharge.id),
				"The Assembly Shop trophy opens the purchase without granting the card")
			story.capture("robot-chain-discharge-available")
			var balance: int = PD.player.money
			await story.apply_skill(loadout)
			tests.check(PD.player.money == balance - discharge.price and PD.campaign.owned_skill_ids.has(discharge.id)
				and PD.player.skill_slot("ultimate").skill == discharge, "The shop sells and equips the ultimate")
			await story.close_shop()
			await story.play_level("robots_math")
			for answer: int in PD.player.skill_slot("ultimate").threshold:
				await story.answer()
			var before: Array[int] = story.battle.enemy_health.duplicate()
			await story.use_skill("ultimate")
			tests.check(story.battle.enemy_health[0] < before[0] and story.battle.enemy_health[1] < before[1],
				"One cast damages both enemies")
		)

		await tests.it("buys a zonal ordinary attack without replacing other skills", func() -> void:
			var owned_before: Array[String] = PD.campaign.owned_skill_ids.duplicate()
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50)])
			story.prepare_profile(100, {"robots_math": Constants.LevelState.GOLD})
			await story.open_map()
			await story.open_shop()
			var tabs: TabContainer = story.shop.tabs
			var tab_bar: TabBar = tabs.get_tab_bar()
			await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
			var loadout: SkillLoadout = story.shop.loadout
			await story.click(loadout.ordinary_button)
			await story.select_skill(loadout, "Искровой импульс")
			tests.check(PD.campaign.owned_skill_ids == owned_before
				and loadout.skill_catalog.has_entry("mage_orbital_pulse")
				and loadout.skill_catalog.has_entry("demon_zoo_abyss_seal")
				and not loadout.skill_catalog.has_entry("warrior_sweeping_strike")
				and not loadout.skill_catalog.has_entry("warrior_root_tap")
				and not PD.campaign.owned_skill_ids.has("mage_magic_bolt"),
				"The profile can browse zonal ordinary attacks without its starter ultimate or removed rewards leaking into the catalog")
			var damage: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
			var guard: SkillEffectRow = loadout.skill_stats.get_child(1) as SkillEffectRow
			tests.check(loadout.skill_action.text == "Купить за 100" and not loadout.skill_action.disabled
				and not PD.campaign.owned_skill_ids.has("mage_spark_bolt"),
				"The robot math trophy opens the first ordinary attack alternative for purchase, not free ownership")
			tests.check(loadout.skill_icon.texture == preload("res://assets/images/icons/skills/cards/robots/mage_spark_bolt.png")
				and loadout.skill_icon.texture != damage.effect_icon.texture
				and loadout.skill_icon.texture != damage.formula.icon.texture
				and loadout.skill_icon.texture != guard.effect_icon.texture
				and loadout.skill_icon.texture != guard.formula.icon.texture,
				"The ordinary reward has its own illustration distinct from damage, debuff and source-stat symbols")
			await story.apply_skill(loadout)
			tests.check(PD.player.money == 0 and PD.campaign.owned_skill_ids.count("mage_spark_bolt") == 1
				and PD.player.skill_slot("basic_attack").skill == DR.skill_by_id("mage_spark_bolt")
				and PD.player.skill_slot("attack").skill == DR.skill_by_id("warrior_power_strike")
				and PD.player.skill_slot("support").skill == DR.skill_by_id("common_heal")
				and PD.player.skill_slot("ultimate").skill == DR.skill_by_id("warrior_sweeping_strike")
				and PD.player.skill_slot("tactic").skill == null
				and PD.campaign.owned_skill_ids.has("warrior_strike")
				and PD.campaign.owned_skill_ids.size() == owned_before.size() + 1,
				"Buying the ordinary attack equips only its slot, keeps the starter attack, healing and ultimate, and leaves the pet empty")
			await story.close_shop()
			await story.play_level("forest_nouns")
			await story.answer()
			tests.check(story.last_result.events.any(func(event: BattleSimulationResult.Event) -> bool:
				return (event is BattleSimulationResult.SkillUsed
					and (event as BattleSimulationResult.SkillUsed).source_slot == Constants.BATTLE_PLAYER_SLOT
					and (event as BattleSimulationResult.SkillUsed).skill == DR.skill_by_id("mage_spark_bolt"))),
				"One correct answer immediately uses the purchased ordinary attack without charging a skill card first")
		)

		await tests.it("keeps the equipped companion on the map and in battle", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(500)])
			var selected: SkillData = DR.skill_by_id("demon_zoo_cthulhu")
			var first: SkillData = DR.skill_by_id("summoner_first_helper")
			PD.campaign.level_ratings["forest_nouns"] = Constants.LevelState.COMPLETED
			PD.campaign.owned_skill_ids.append_array([first.id, selected.id])
			PD.campaign.unlocked_skill_ids.append_array([first.id, selected.id])
			PD.player.skill_slot("tactic").skill = first
			story.refresh_player()
			await story.open_map()
			var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
			tests.check(panda.companion.body_art.texture == first.pet.actor.body_parts.body_texture, "The map starts with the equipped pet")
			var loadout: SkillLoadout = await story.open_skill_shop("tactic")
			await story.select_skill(loadout, selected.display_name)
			await story.apply_skill(loadout)
			await story.close_shop()
			tests.check(panda.companion.is_visible_in_tree() and panda.companion.body_art.texture == selected.pet.actor.body_parts.body_texture,
				"The map shows the selected pet beside the panda")
			story.capture("companion-map")
			var clips: Array[StringName] = []
			panda.companion.player.animation_started.connect(func(clip: StringName) -> void: clips.append(clip))
			await story.select_level("forest_adjectives")
			tests.check(panda.companion.global_position.x < panda.global_position.x and clips.has(&"flee"),
				"The companion runs behind the panda")
			tests.check(panda.companion.player.current_animation == &"idle", "The companion rests on arrival")
			await story.click(story.map_ui.level_card.close_button)
			await story.select_level("forest_nouns")
			tests.check(panda.companion.global_position.x > panda.global_position.x, "The companion follows the change of direction")
			await story.play_selected()
			var rig: BaseEnemyRig = story.battle.pet_visual.visual.get_child(0) as BaseEnemyRig
			tests.check(rig.is_visible_in_tree() and rig.player.is_playing(), "The companion is animated from the start")
			for answer: int in 4:
				await story.answer()
			tests.check(story.skill_card("tactic") == null and story.battle.pet.data.id == selected.pet.actor.id and not story.battle.can_use_skill(4)
				and story.battle.charges[4] == 0 and rig.is_visible_in_tree()
				and story.battle.simulation.snapshot().enemies[0].modifier_turns(Constants.CombatStat.MAGIC_DEFENSE, -1) == 4,
				"The same companion acts on answers without a charged card")
			story.capture("companion-battle")
		)
	)
	await tests.finish()
