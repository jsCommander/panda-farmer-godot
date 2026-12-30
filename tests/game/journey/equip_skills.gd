extends Node

# --- Constants ---

const QuestLog = preload("res://components/ui/ui_quest_log.gd")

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

func _talk(area: WalkArea, place: WalkArea.Place) -> void:
	await story.click_at(area.screen_point(place))
	if not await story.until(func() -> bool: return is_instance_valid(area.conversation) and area.conversation.current_dialog is DialoguePanel, "Speak with the artisan"):
		return
	var dialog: DialogManager = area.conversation
	await story.click_at(Vector2(960, 900))
	await story.capture_portrait("talk-" + str(place))
	for i: int in 5:
		if not is_instance_valid(dialog) or not dialog.is_open:
			break
		await story.click_at(Vector2(960, 900))


func _run() -> void:
	await tests.describe("Skill loadout", func() -> void:
		await tests.it("requires both stones before the first landing", func() -> void:
			PD.restore({})
			await story.open_map(false)
			tests.check(not story.map_ui.actions.visible and not story.map.dialog_manager.is_open, "The ship approaches the reef before the lesson")
			story.capture("arrival")
			await get_tree().create_timer(2.6, true, false, true).timeout
			story.capture("impact")
			await story.until(func() -> bool: return story.map.dialog_manager.current_dialog is ShopDialog, "The wreck opens the deck")
			var ship: ShopDialog = story.map.dialog_manager.current_dialog as ShopDialog
			if not story.check(ship != null and ship.captain.visible and ship.camp.area.visible, "The captain meets the panda on deck"):
				return
			await story.capture_portrait("captain")
			tests.check(PD.campaign.owned_skill_ids.size() == 2 and not PD.player.is_skill_equipped("mage_fireball")
				and not PD.player.is_skill_equipped("common_heal"), "Both starter gems are in the case")
			await story.click(ship.accept)
			tests.check(not ship.content_view.visible and ship.close_button.disabled and ship.lesson.visible, "Prepare on deck before landing")
			tests.check(ship.camp.marker.is_visible_in_tree() and ship.camp.marker.target == WalkArea.Place.CHEST, "The captain points to the chest first")
			story.capture("deck-chest")
			await story.click_at(ship.camp.area.screen_point(WalkArea.Place.CHEST))
			if not await story.until(func() -> bool: return ship.item_action.is_visible_in_tree() and ship.content_view.scale == Vector2.ONE, "Pick up the stick"):
				return
			tests.check(not PD.player.is_item_equipped("captain_twig"), "Picking up does not equip")
			story.capture("stick")
			await story.click(ship.item_action)
			tests.check(PD.player.is_item_equipped("captain_twig") and ship.captain.visible and not ship.content_view.visible, "The captain acknowledges the equipped weapon")
			await story.capture_portrait("armed")
			await story.click(ship.accept)
			tests.check(ship.camp.marker.is_visible_in_tree() and ship.camp.marker.target == WalkArea.Place.MAGIC
				and ship.camp.marker.ring.visible and ship.close_button.disabled, "Point out the amulet after equipping the stick")
			await story.frames(6)
			story.capture("amulet")
			await story.click_at(ship.camp.area.screen_point(WalkArea.Place.MAGIC))
			await story.until(func() -> bool: return ship.content_view.visible and ship.content_view.scale == Vector2.ONE, "The case opens")
			story.capture("case")
			await story.select_skill(ship.loadout, "Огненный шар")
			await story.apply_skill(ship.loadout)
			await story.click(ship.back)
			await story.walk_to(ship.camp.area, WalkArea.Place.GANGWAY)
			await story.frames(20)
			tests.check(ship.camp.area.visible and ship.close_button.disabled and PD.campaign.visited_zone_ids.is_empty(),
				"The gangway stays locked with just one gem")
			await story.walk_to(ship.camp.area, WalkArea.Place.MAGIC)
			await story.until(func() -> bool: return ship.content_view.visible and ship.content_view.scale == Vector2.ONE, "The case reopens")
			await story.click(ship.loadout.slots[1])
			await story.select_skill(ship.loadout, "Лечение")
			await story.apply_skill(ship.loadout)
			story.capture("ready")
			await story.click(ship.back)
			tests.check(PD.ready_to_land() and not ship.close_button.disabled and not ship.camp.marker.visible, "The weapon and both gems unlock landing")
			tests.check(ship.captain.visible and ship.camp.area.visible and PD.campaign.first_landing, "The captain gives orders on deck before landing")
			await story.capture_portrait("deck-orders")
			await story.click(ship.accept)
			await story.frames(10)
			tests.check(ship.camp.marker.is_visible_in_tree() and ship.camp.marker.target == WalkArea.Place.GANGWAY
				and not ship.close_button.visible, "The gangway is the landing target")
			story.capture("deck")
			await story.click_at(ship.camp.area.screen_point(WalkArea.Place.GANGWAY))
			await story.until(func() -> bool: return story.map.dialog_manager.current_dialog is DialoguePanel, "Meet the guide")
			await story.finish_story()
			await story.frames(10)
			tests.check(not PD.campaign.first_landing and PD.ready_to_land() and not story.map.dialog_manager.is_open
				and story.map.walk.location == IslandScenery.PORT, "Both gems unlock the first landing at the pier")
			story.capture("wreck")
			await story.click(story.map_ui.journal)
			var log_view: QuestLog = story.map.dialog_manager.current_dialog as QuestLog
			if not story.check(log_view != null and log_view.tasks.item_count == 5, "Three key quests, the gate and the current lesson"):
				return
			story.capture("journal")
			await story.click(log_view.travel)
			var walk: IslandWalk = story.map.walk
			await story.until(func() -> bool: return walk.location.distance_to(walk.points[0]) < IslandWalk.REACH, "Follow the western trail")
			await story.frames(10)
			story.capture("guards")
			tests.check(walk.prisoners[0].gate.visible and not PD.campaign.merchant_rescued and not story.map_ui.is_level_preview_visible(), "See the prisoner before starting combat")
		)

		await tests.it("repairs the ship and visits the rescued crew", func() -> void:
			story.prepare_profile(100, {"forest_nouns": Constants.LevelState.COMPLETED,
				"forest_verbs": Constants.LevelState.COMPLETED})
			await story.open_map()
			for index: int in [0, 2]:
				var walk: IslandWalk = story.map.walk
				walk.approach_encounter(index)
				if not await story.until(func() -> bool: return story.map_ui.interact.visible and walk.location.distance_to(walk.points[index]) < IslandWalk.REACH, "Reach the locked cage"):
					return
				tests.check(not PD.campaign.rescued(index == 2), "Winning does not send the prisoner aboard")
				await story.frames(10)
				story.capture("prison-" + str(index))
				await story.click(story.map_ui.interact)
				var panel: DialoguePanel = story.map.dialog_manager.current_dialog as DialoguePanel
				if not story.check(panel != null, "Opening the cage starts a conversation"):
					return
				await story.capture_portrait("rescue-" + str(index))
				await story.finish_story()
				tests.check(PD.campaign.rescued(index == 2) and index not in walk.prisoners, "The prisoner boards after the conversation")
			PD.restore(PD.serialize())
			tests.check(PD.campaign.merchant_rescued and PD.campaign.smith_rescued, "The crew survives reload")
			PD.campaign.stock = {"wood": 5, "ore_0": 3, "essence_3": 2}
			await story.open_shop()
			await story.click(story.shop.back)
			for level: int in [0, CampaignData.REPAIRED_SHIP_LEVEL]:
				await story.walk_to(story.shop.camp.area, WalkArea.Place.CAPTAIN)
				if not await story.until(func() -> bool: return story.shop.yard.visible, "Speak with the captain"):
					return
				await story.capture_portrait("repair" if level == 0 else "refit")
				var yard: ShopDialog.Shipyard = story.shop.yard
				await story.click(yard.cargo)
				await story.click(yard.hold if level == 0 else yard.breach)
				tests.check(PD.campaign.ship_level == level, "A different compartment cannot spend the cargo")
				if level == 0:
					await story.click(yard.breach)
					tests.check(PD.campaign.ship_level == 2 and PD.campaign.aboard(false) and PD.campaign.aboard(true)
						and not PD.campaign.has_cabin(CampaignData.Cabin.PETS) and PD.campaign.stock.wood == 5
						and PD.campaign.ore == 3 and PD.campaign.essence == 2 and PD.player.money == 100,
						"Boards restore both cabins without spending battle loot")
				else:
					await story.drag(yard.cargo, yard.kennel)
					tests.check(PD.campaign.has_cabin(CampaignData.Cabin.PETS) and PD.player.money == 100
						and PD.campaign.stock.wood == 0 and PD.campaign.ore == 0 and PD.campaign.essence == 0,
						"Only the additional cabin consumes materials")
					await story.frames(42)
					story.capture("shipyard")
				await story.click(yard.back)
			await story.walk_to(story.shop.camp.area, WalkArea.Place.FIRE)
			await story.until(func() -> bool: return story.shop.camp.seated, "Walk to the fire")
			await story.frames(8)
			story.capture("rescued")
			var dialogs: DialogManager = story.map.dialog_manager
			await story.walk_to(story.shop.camp.area, WalkArea.Place.MERCHANT)
			if not await story.until(func() -> bool: return dialogs.current_dialog is Workshop, "Meet the merchant"):
				return
			var store: Workshop = dialogs.current_dialog as Workshop
			await story.frames(5)
			await story.click_at(Vector2(960, 900))
			await story.click_at(Vector2(960, 900))
			story.capture("walk-store")
			await _talk(store.area, WalkArea.Place.MERCHANT)
			tests.check(not store.shelf.visible and not store.stage.visible, "Talking does not open the shop")
			await story.walk_to(store.area, WalkArea.Place.SHELF)
			await story.until(func() -> bool: return store.shelf.visible, "The shelf offers recipes")
			await story.click(store.leave)
			await story.walk_to(store.area, WalkArea.Place.POTION)
			await story.until(func() -> bool: return store.area.bubble.visible, "Inspect a potion")
			await story.frames(4)
			story.capture("potion")
			await story.walk_to(store.area, WalkArea.Place.DOOR)
			await story.until(func() -> bool: return store.area.location.y < -5.0, "Approach the door between the shelves")
			story.capture("door")
			if not await story.until(func() -> bool: return dialogs.current_dialog is ShopDialog, "Return from trading"):
				return
			story.shop = dialogs.current_dialog as ShopDialog
			await story.frames(4)
			story.capture("west-camp")
			await story.walk_to(story.shop.camp.area, WalkArea.Place.SMITH)
			if not await story.until(func() -> bool: return dialogs.current_dialog is MagicForge, "Meet the smith"):
				return
			var forge: MagicForge = dialogs.current_dialog as MagicForge
			await story.frames(5)
			story.capture("walk-forge")
			await _talk(forge.area, WalkArea.Place.SMITH)
			tests.check(not forge.stage.visible, "Talking does not start forging")
			await story.click_at(forge.area.screen_point(WalkArea.Place.ANVIL))
			await story.until(func() -> bool: return forge.stage.visible, "The anvil opens forging")
			await story.click(forge.back)
			await story.walk_to(forge.area, WalkArea.Place.COAL)
			await story.until(func() -> bool: return forge.area.bubble.visible, "Inspect coal beside the hearth")
			await story.frames(8)
			story.capture("coal")
			await story.walk_to(forge.area, WalkArea.Place.DOOR)
			if not await story.until(func() -> bool: return dialogs.current_dialog is ShopDialog, "Return from forging"):
				return
			story.shop = dialogs.current_dialog as ShopDialog
			await story.close_shop()
		)

		await tests.it("selects a rear enemy and previews surviving area targets", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(30), StoryBattle.enemy(10), StoryBattle.enemy(50)])
			await story.open_map()
			await story.play_level("forest_nouns")
			var enemies: Array[BattleFighter] = story.battle.enemies
			await story.click_at(enemies[1].get_global_transform_with_canvas() * Vector2(0, -80))
			await story.answer()
			await story.answer()
			tests.check(story.battle.enemy_health.slice(0, 3) == [20, 10, 50], "Clicking a rear enemy cannot redirect the weapon")
			await story.click(story.skill_card("card_2"))
			tests.check(story.battle.player.health_display.preview.text == "+6" and story.battle.player.aim.visible
				and story.battle.player_health == 30, "The preview caps healing at the six missing HP without applying it")
			story.capture("heal-ring")
			await story.click_at(story.battle.skill_target_point(0))
			tests.check(story.skill_activations == 0, "An enemy cannot confirm a healing card")
			var strike: BattleSkillCard = story.skill_card("card_1")
			await story.click(strike)
			await story.click(strike)
			await story.click_at(story.battle.skill_target_point(1))
			tests.check(story.skill_activations == 0 and story.battle.light == 2, "Cancelling costs no light")
			await story.click(strike)
			var aim: InputEventMouseMotion = InputEventMouseMotion.new()
			aim.position = story.battle.skill_target_point(1)
			get_viewport().push_input(aim, true)
			await story.frames()
			tests.check(strike.raised and story.battle.light == 2 and story.skill_activations == 0
				and enemies[1].health_display.preview.text == "−10" and not story.battle.player.health_display.preview.visible,
				"Aiming replaces the healing forecast with damage while keeping the light unspent")
			story.capture("attack-arrow")
			await story.click_at(aim.position)
			await story.battle_idle()
			tests.check(story.battle.enemy_health.slice(0, 3) == [20, 0, 50] and story.battle.light == 0
				and story.battle.turns == 2, "The second click spends light and hits only the chosen enemy")
			for i: int in 3:
				await story.answer()
			var card: BattleSkillCard = story.skill_card("card_3")
			await story.click(card)
			tests.check(card.raised and enemies[0].health_display.preview.text == "−5"
				and enemies[2].health_display.preview.text == "−6" and not enemies[1].aim.visible
				and story.battle.light == 5, "Area damage previews actual HP loss for each living enemy")
			story.capture("area-targets")
			await story.click_at(story.battle.skill_target_point(2))
			await story.battle_idle()
			tests.check(story.battle.enemy_health.slice(0, 3) == [0, 0, 44], "The area attack hits both marked enemies")
		)

		await tests.it("spends shared light on healing between enemy volleys", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50, 3), StoryBattle.enemy(50, 2)])
			await story.open_map()
			await story.play_level("forest_nouns")
			var support: BattleSkillCard = story.skill_card("card_2")
			var full: int = story.battle.player_stats.max_health
			tests.check(story.battle.player_health == full and story.battle_ui.panda_data.health == full
				and PD.player.money == 0 and PD.player.skill_slot("card_2").skill == DR.skill_by_id("common_heal")
				and PD.campaign.owned_skill_ids.has("common_heal") and support.is_visible_in_tree() and support.disabled,
				"A fresh profile starts at full health with a free healing card")
			story.capture("starter-health-and-healing")
			await story.answer(false)
			tests.check(story.battle.player_health == full - 5 and story.battle.light == 0 and support.disabled,
				"Both enemies act on a mistake without granting light")
			await story.answer()
			tests.check(story.battle.player_health == full - 10 and story.battle.light == 1 and not support.disabled and story.skill_card("card_1").disabled,
				"One light pays for healing before the attack card is ready")
			story.capture("shared-light-ready")
			var question: LearningQuestion = story.battle.question
			await story.click(support)
			tests.check(story.battle.player_health == full - 10 and story.battle.light == 1
				and story.battle.player.health_display.preview.visible, "Selecting healing only shows the forecast")
			await story.click_at(story.battle.skill_target_point(Constants.BATTLE_PLAYER_SLOT))
			await story.battle_idle()
			var healed: int = full - 10 + roundi(full * .2)
			tests.check(story.battle.player_health == healed and story.battle_ui.panda_data.health == healed
				and story.battle.light == 0 and support.disabled and story.skill_card("card_1").disabled
				and story.battle.question == question and story.battle.turns == 2 and PD.player.money == 0,
				"Healing spends one light and does not provoke a response")
			story.capture("shared-light-spent")
			for i: int in ceili(healed / 5.0):
				await story.answer(false)
			tests.check(story.battle.player_health == 0 and story.battle.state == Constants.BattleState.DEFEAT,
				"Enemy volleys end the battle when health runs out")
		)

		await tests.it("offers starter healing for free without replacing an old empty support assignment", func() -> void:
			var saved: Dictionary = PD.serialize()
			saved.campaign.owned_skill_ids.erase("common_heal")
			saved.campaign.unlocked_skill_ids.erase("common_heal")
			for assignment: Dictionary in saved.player.skill_slots:
				if assignment.slot_id == "card_2":
					assignment.skill_id = ""
			PD.restore(saved)
			tests.check(PD.player.skill_slot("card_2").skill == null and PD.campaign.owned_skill_ids.has("common_heal")
				and PD.player.money == 0 and PD.effective_stats.max_health == DR.data.player.max_health,
				"An old profile receives the new base health and free starter ownership without overwriting an explicitly empty support slot")
			await story.open_map()
			var loadout: SkillLoadout = await story.open_skill_shop("card_2")
			await story.select_skill(loadout, DR.skill_by_id("common_heal").display_name)
			var healing: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
			tests.check(loadout.skill_action.text == "Вставить" and not loadout.skill_action.disabled
				and healing.formula.parameter_value.text == "20%"
				and healing.get_global_rect().encloses(healing.formula.get_global_rect())
				and healing.get_global_rect().encloses(healing.description.get_global_rect()),
				"The shop clearly shows only the healing percentage and offers assignment without a price or trophy requirement")
			story.capture("starter-heal-details")
			await story.apply_skill(loadout)
			tests.check(PD.player.skill_slot("card_2").skill == DR.skill_by_id("common_heal") and PD.player.money == 0,
				"An existing player can equip the starter heal without paying or replaying a lesson")
		)

		await tests.it("earns a support alternative without losing the free starting heal", func() -> void:
			var reward: SkillData = DR.level_by_id("forest_adjectives").reward as SkillData
			story.prepare_single_wave("forest_adjectives", [StoryBattle.enemy(5)])
			story.prepare_profile(reward.price, {"forest_nouns": Constants.LevelState.COMPLETED})
			tests.check(not PD.campaign.is_content_unlocked(reward) and not PD.campaign.owned_skill_ids.has(reward.id)
				and PD.player.skill_slot("card_2").skill != reward,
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
			var loadout: SkillLoadout = await story.open_skill_shop("card_2")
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
				and PD.player.skill_slot("card_2").skill == reward and PD.campaign.owned_skill_ids.has("common_heal"),
				"Buying the shield equips it and charges its price without removing free healing ownership")
			await story.select_skill(loadout, DR.skill_by_id("common_heal").display_name)
			tests.check(loadout.skill_action.text == "Вставить" and not loadout.skill_action.disabled,
				"The starting heal remains a free alternative after buying the shield")
			await story.apply_skill(loadout)
			tests.check(PD.player.skill_slot("card_2").skill == DR.skill_by_id("common_heal")
				and PD.player.money == money - reward.price and PD.campaign.owned_skill_ids.has(reward.id),
				"Switching back to the heal costs nothing and keeps the purchased shield")
		)

		await tests.it("starts with a free attack and ultimate and charges both through correct answers", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50), StoryBattle.enemy(50), StoryBattle.enemy(50)])
			await story.open_map()
			await story.play_level("forest_nouns")
			var card: BattleSkillCard = story.skill_card("card_3")
			var attack: BattleSkillCard = story.skill_card("card_1")
			tests.check(PD.player.money == 0 and PD.player.skill_slot("card_3").skill == DR.skill_by_id("warrior_sweeping_strike")
				and PD.player.skill_slot("card_1").skill == DR.skill_by_id("warrior_power_strike")
				and PD.campaign.owned_skill_ids.has(PD.player.skill_slot("card_1").skill.id)
				and PD.campaign.owned_skill_ids.has(PD.player.skill_slot("card_3").skill.id)
				and card.is_visible_in_tree() and card.disabled and attack.is_visible_in_tree() and attack.disabled,
				"The new panda receives and equips one attack and one ultimate for free, with both uncharged cards visible")
			story.capture("free-starter-skill-cards")
			for answer: int in 3:
				await story.answer()
			tests.check(not attack.disabled and not card.disabled and story.battle.light == 5 and story.battle.enemy_health.slice(0, 3) == [35, 50, 50],
				"The third consecutive correct answer fills the meter")
			await story.use_skill("card_1")
			tests.check(story.battle.enemy_health.slice(0, 3) == [25, 50, 50]
				and story.battle.light == 3 and not attack.disabled and card.disabled
				and story.battle.turns == 3 and PD.player.money == 0,
				"The starter attack deals ten damage and leaves enough light for a second attack but not an ultimate")
			for answer: int in 2:
				await story.answer()
			tests.check(not card.disabled and story.battle.light == 5 and story.battle.enemy_health.slice(0, 3) == [9, 50, 50],
				"Two answers replenish the ultimate and trigger both ticks of the heavy strike's burn")
			await story.use_skill("card_3")
			tests.check(story.battle.enemy_health.slice(0, 3) == [3, 44, 44]
				and story.battle.light == 1 and card.disabled
				and story.battle.turns == 5 and PD.player.money == 0,
				"The free ultimate deals one six-damage physical hit to each enemy, spends its charge and does not answer or spend coins")
			var state: BattleSimulationState = story.battle.simulation.snapshot()
			tests.check(state.player.statuses.is_empty() and state.enemies.slice(0, 3).all(
				func(enemy: BattleCombatantState) -> bool: return enemy.status_turns(SkillEffectData.Kind.BURN) == 2),
				"The fire ultimate leaves two ticks of burn on each surviving target")
			await story.answer()
			tests.check(story.battle.light == 5 and story.battle.simulation.snapshot().combo == 6,
				"The sixth correct answer refills the meter from one light after an ultimate")
			story.capture("free-starter-ultimate")
		)

		await tests.it("uses an owned attack chosen in the shop in the next battle", func() -> void:
			var skill: SkillData = StorySkills.lightning()
			story.prepare_skill(skill)
			PD.campaign.owned_skill_ids.append(skill.id)
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50)])
			await story.open_map()
			var loadout: SkillLoadout = await story.open_skill_shop("card_1")
			await story.select_skill(loadout, skill.display_name)
			await story.apply_skill(loadout)
			tests.check(PD.player.skill_slot("card_1").skill == skill and PD.player.money == 0,
				"An owned attack is assigned without payment")
			await story.close_shop()
			await story.play_level("forest_nouns")
			tests.check(story.skill_card("card_1").skill_icon.texture == skill.icon_texture,
				"The next battle offers the attack chosen through the shop")
			for answer: int in 3:
				await story.answer()
			await story.use_skill("card_1")
			tests.check(story.battle.enemy_health[0] == 25 and story.battle.turns == 3
				and story.last_result.events.any(func(event: BattleSimulationResult.Event) -> bool:
					return (event is BattleSimulationResult.SkillUsed
						and (event as BattleSimulationResult.SkillUsed).skill == skill)),
				"The chosen attack charges from real answers and deals its ten damage without answering another question")
		)

		await tests.it("equips four different cards alongside a pet and swaps their positions", func() -> void:
			var extra: SkillData = DR.skill_by_id("robots_chain_discharge")
			var pet: SkillData = DR.skill_by_id("summoner_first_helper")
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(500)])
			PD.campaign.owned_skill_ids.append_array([pet.id, extra.id])
			PD.campaign.unlocked_skill_ids.append_array([pet.id, extra.id])
			PD.campaign.recipes.append_array([pet.id, extra.id])
			PD.campaign.trainer_rescued = true
			await story.open_map()
			await story.open_shop(PandaCamp.Station.PETS)
			await story.click(story.shop.pen.animals[pet.id])
			await story.click(story.shop.pen.take)
			await story.visit_station(PandaCamp.Station.MAGIC)
			var loadout: SkillLoadout = story.shop.loadout
			var fourth: SkillSlotButton = loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("card_4"))]
			await story.click(fourth)
			tests.check(loadout.slots.size() == 4 and PD.player.skill_slot("pet").skill == pet
				and not loadout.skill_catalog.has_entry(pet.id) and loadout.skill_catalog.has_entry("common_heal")
				and loadout.skill_catalog.has_entry("warrior_power_strike") and loadout.skill_catalog.has_entry(extra.id),
				"The amulet offers every card category and leaves the companion alone")
			await story.select_skill(loadout, extra.display_name)
			await story.apply_skill(loadout)
			tests.check(PD.player.skill_slot("card_4").skill == extra and fourth.light_cost.get_child_count() == 4,
				"The fourth slot accepts a second ultimate with its four-light cost")
			await story.select_skill(loadout, DR.skill_by_id("common_heal").display_name)
			tests.check(loadout.skill_action.text == "Поменять местами", "An equipped card can be swapped, not duplicated")
			await story.apply_skill(loadout)
			tests.check(PD.player.skill_slot("card_4").skill.id == "common_heal" and PD.player.skill_slot("card_2").skill == extra,
				"The previous card moves into the vacated position")
			story.capture("four-card-loadout")
			await story.close_shop()
			PD.restore(PD.serialize())
			await story.frames()
			await story.finish_story()
			await story.select_level("forest_nouns")
			await story.frames(4)
			story.capture("reloaded")
			await story.play_selected()
			if story.battle == null:
				return
			await story.answer()
			await story.answer()
			tests.check(story.battle.pet.data.id == pet.pet.actor.id and story.battle_ui.skill_hand.cards.size() == 4
				and story.skill_card("card_2").disabled and story.skill_card("card_3").disabled
				and not story.skill_card("card_1").disabled and not story.skill_card("card_4").disabled,
				"After reload both ultimates need four light while attack and healing need two")
			story.capture("four-cards-and-pet")
			await story.use_skill("card_4")
			tests.check(story.battle.light == 0 and story.battle.player_health == PD.effective_stats.max_health,
				"The fourth card spends two light and heals the panda")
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
			var loadout: SkillLoadout = await story.open_skill_shop("card_3")
			await story.select_skill(loadout, discharge.display_name)
			tests.check(not loadout.skill_action.disabled and not PD.campaign.owned_skill_ids.has(discharge.id),
				"The Assembly Shop trophy opens the purchase without granting the card")
			story.capture("robot-chain-discharge-available")
			var balance: int = PD.player.money
			await story.apply_skill(loadout)
			tests.check(PD.player.money == balance - discharge.price and PD.campaign.owned_skill_ids.has(discharge.id)
				and PD.player.skill_slot("card_3").skill == discharge, "The shop sells and equips the ultimate")
			await story.close_shop()
			await story.play_level("robots_math")
			for answer: int in PD.player.skill_slot("card_3").threshold:
				await story.answer()
			var before: Array[int] = story.battle.enemy_health.duplicate()
			await story.use_skill("card_3")
			tests.check(story.battle.enemy_health[0] < before[0] and story.battle.enemy_health[1] < before[1],
				"One cast damages both enemies")
		)

		await tests.it("weapon provides its attack without a separate reward or purchase", func() -> void:
			var owned_before: Array[String] = PD.campaign.owned_skill_ids.duplicate()
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50)])
			var weapon: ItemData = DR.item_by_id("robots_tesla_coil")
			story.prepare_profile(weapon.price, {"robots_nouns": Constants.LevelState.GOLD})
			await story.open_map()
			await story.open_shop()
			await story.select_item(weapon.id)
			tests.check(story.shop.item_description.text.contains(weapon.basic_attack.display_name),
				"The shop previews the attack before buying the weapon")
			story.capture("weapon-attack")
			await story.click(story.shop.item_action)
			tests.check(PD.player.money == 0 and PD.campaign.owned_skill_ids == owned_before
				and PD.player.weapon_attack(DR.data.items) == DR.skill_by_id("mage_spark_bolt")
				and PD.player.skill_slot("card_1").skill == DR.skill_by_id("warrior_power_strike")
				and PD.player.skill_slot("card_2").skill == DR.skill_by_id("common_heal")
				and PD.player.skill_slot("card_3").skill == DR.skill_by_id("warrior_sweeping_strike")
				and PD.player.skill_slot("pet").skill == null
				and not PD.campaign.is_content_unlocked(weapon.basic_attack)
				and PD.player.is_item_equipped(weapon.id),
				"The weapon sets the answer attack and leaves card assignments alone")
			await story.click(story.shop.item_action)
			tests.check(PD.player.weapon_attack(DR.data.items).id == "warrior_strike", "Removing the weapon restores the unarmed hit")
			await story.click(story.shop.item_action)
			await story.close_shop()
			var loadout: SkillLoadout = await story.open_skill_shop("card_1")
			tests.check(loadout.slots.size() == 4 and PD.player.skill_slot("basic_attack") == null and not loadout.skill_catalog.has_entry("mage_spark_bolt"),
				"The weapon strike cannot be bought or assigned as a card")
			story.capture("weapon-skills")
			await story.close_shop()
			PD.restore(PD.serialize())
			await story.play_level("forest_nouns")
			await story.answer()
			tests.check(story.last_result.events.any(func(event: BattleSimulationResult.Event) -> bool:
				return (event is BattleSimulationResult.SkillUsed
					and (event as BattleSimulationResult.SkillUsed).source_slot == Constants.BATTLE_PLAYER_SLOT
					and (event as BattleSimulationResult.SkillUsed).skill == DR.skill_by_id("mage_spark_bolt"))),
				"One correct answer uses the weapon attack")
		)

		await tests.it("keeps the equipped companion on the map and in battle", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(500)])
			var selected: SkillData = DR.skill_by_id("demon_zoo_cthulhu")
			var first: SkillData = DR.skill_by_id("summoner_first_helper")
			PD.campaign.level_ratings["forest_nouns"] = Constants.LevelState.COMPLETED
			PD.campaign.owned_skill_ids.append_array([first.id, selected.id])
			PD.campaign.trainer_rescued = true
			PD.campaign.unlocked_skill_ids.append_array([first.id, selected.id])
			PD.player.skill_slot("pet").skill = first
			story.refresh_player()
			await story.open_map()
			var panda: MapPanda = story.map.walk.walker
			tests.check(panda.companion.body_art.texture == first.pet.actor.body_parts.body_texture, "The map starts with the equipped pet")
			await story.open_shop(PandaCamp.Station.PETS)
			var pen: PetPen = story.shop.pen
			await story.click(pen.animals[selected.id])
			story.capture("pen")
			tests.check(pen.take.visible and PD.player.skill_slot("pet").skill == first, "Preview keeps the companion")
			await story.click(pen.take)
			await story.click(story.shop.back)
			var camp: PandaCamp = story.shop.camp
			tests.check(camp.panda.companion.body_art.texture == selected.pet.actor.body_parts.body_texture,
				"The new companion joins the panda in camp")
			var start: Vector2 = camp.area.location
			await story.click_at(camp.area.get_global_transform_with_canvas() * Vector2(650, 914))
			await story.until(func() -> bool: return camp.area.location.distance_to(start) > 1, "Walk freely across camp")
			await story.frames(12)
			story.capture("camp")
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
			Input.action_press("ui_left")
			await story.frames(4)
			Input.action_release("ui_left")
			tests.check(story.map.walk.hero.flip_h and panda.companion.position.x < 0,
				"The mirrored island sprite puts the companion on the right when walking left")
			await story.select_level("forest_nouns")
			await story.play_selected()
			var rig: BaseEnemyRig = story.battle.pet_visual.visual.get_child(0) as BaseEnemyRig
			tests.check(rig.is_visible_in_tree() and rig.player.is_playing(), "The companion is animated from the start")
			for answer: int in 4:
				await story.answer()
			tests.check(story.skill_card("pet") == null and story.battle.pet.data.id == selected.pet.actor.id and not story.battle.can_use_skill(4)
				and rig.is_visible_in_tree()
				and story.battle.simulation.snapshot().enemies[0].modifier_turns(Constants.CombatStat.MAGIC_DEFENSE, -1) == 4,
				"The same companion acts on answers without a charged card")
			story.capture("companion-battle")
		)
	)
	await tests.finish()
