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
		await tests.it("forges an epic fireball and equips a matching set", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(100)])
			PD.campaign.owned_skill_ids.append("mage_fireball")
			PD.campaign.owned_item_ids.assign(["necropolis_cuirass", "necropolis_boot", "necropolis_bone_helmet", "rootbreaker"])
			PD.campaign.recipes.assign(["mage_fireball", "rootbreaker"])
			PD.player.forge_ranks["mage_fireball"] = 2
			PD.campaign.stock = {"ore_1": 8, "essence_6": 5, "ore_0": 5, "essence_3": 2}
			await story.open_map()
			await story.use_compass(IslandScenery.FORGE)
			if not await story.until(func() -> bool: return story.map.dialog_manager.current_dialog is MagicForge, "Reach forge"):
				return
			var forge: MagicForge = story.map.dialog_manager.current_dialog as MagicForge
			await _load_forge(forge)
			story.capture("epic")
			tests.check(forge.action.disabled and forge.message.text.contains("огня"), "Ice cannot replace fire")
			PD.campaign.stock["essence_5"] = 5
			await story.click(forge.change)
			await story.click(forge.patterns[0])
			await story.click(forge.action)
			story.capture("upgrade")
			await story.click(forge.action)
			await _solve(forge)
			tests.check(PD.player.forge_ranks["mage_fireball"] == 3 and PD.campaign.stock["essence_6"] == 5
				and PD.campaign.stock["essence_5"] == 0 and PD.campaign.stock["ore_1"] == 0, "Epic upgrade only spends silver and fire")
			await story.click(forge.change)
			await story.click(forge.patterns[1])
			await story.click(forge.action)
			await story.click(forge.action)
			await _solve(forge)
			await story.click(forge.back)
			await story.click(forge.exit)
			PD.restore(PD.serialize())
			tests.check(PD.player.forge_ranks.get("rootbreaker") == 1 and PD.player.forge_ranks["mage_fireball"] == 3, "Both ranks survive reload")
			await story.open_shop()
			for id: String in PD.campaign.owned_item_ids:
				await story.select_item(id)
				await story.click(story.shop.item_action)
			tests.check(PD.player.equipped_items().size() == 4 and PD.effective_stats.strength == PD.player.strength + 4, "Four slots and upgraded weapon apply")
			story.capture("outfit")
			await story.close_shop()
			var loadout: SkillLoadout = await story.open_skill_shop("card_1")
			var gem: CatalogTile = await story.select_skill(loadout, "Огненный шар")
			story.capture("gem-case")
			await story.drag(gem, loadout.slots[0])
			tests.check(PD.player.skill_slot("card_1").skill.id == "mage_fireball", "Dragging the stone sets the spell")
			story.capture("affinity")
			await story.close_shop()
			await story.play_level("forest_nouns")
			var spell: SkillData = story.battle.skill_slots[0].skill
			tests.check(spell.id == "mage_fireball" and spell.resonance and is_equal_approx(spell.effects[1].damage_multiplier, 1.45)
				and DR.skill_by_id(spell.id).effects[1].damage_multiplier == 0.5, "Epic burn doubles only on the equipped battle copy")
			story.capture("armored-battle")
			await story.answer()
			await story.answer()
			await story.click(story.skill_card("card_1"))
			story.capture("aim-fireball")
			await story.click_at(story.battle.skill_target_point(0))
			await story.frames(12)
			story.capture("cast-fireball")
			await story.battle_idle()
			tests.check(story.skill_activations == 1 and story.battle.enemy_health[0] < 82, "Aimed fireball hits the monster")
		)
		await tests.it("buys a spell recipe and crafts it once after restoring the profile", func() -> void:
			story.prepare_profile(1000, {})
			await story.open_map()
			await story.use_compass(IslandScenery.MERCHANT)
			if not await story.until(func() -> bool: return story.map.dialog_manager.current_dialog is Workshop, "Reach merchant"):
				return
			var shop: Workshop = story.map.dialog_manager.current_dialog as Workshop
			await _choose(shop, 0)
			var recipe_title: String = shop.title.text
			await story.click(shop.action)
			var spell: String = "warrior_blade_whirlwind"
			tests.check(spell in PD.campaign.recipes and not spell in PD.campaign.owned_skill_ids, "Recipe grants no spell by itself")
			tests.check(shop.shelf.visible and spell not in shop.recipe_ids, "The purchased scroll leaves the shelf")
			await story.click(shop.leave)
			await story.click(shop.exit)
			await story.frames(15)
			story.capture("merchant")
			await story.open_shop(PandaCamp.Station.RECIPES)
			tests.check(story.shop.recipes.is_visible_in_tree() and story.shop.recipes.item_count == 1
				and story.shop.recipes.get_item_text(0).contains(recipe_title), "Purchased scroll is in the recipe book")
			story.capture("recipe-book")
			await story.click(story.shop.back)
			var camp: PandaCamp = story.shop.camp
			story.capture("camp")
			await story.walk_to(camp.area, WalkArea.Place.FIRE)
			await story.until(func() -> bool: return camp.seated, "Sit by the fire")
			await get_tree().create_timer(0.5).timeout
			story.capture("rest")
			await story.walk_to(camp.area, WalkArea.Place.FIRE)
			await story.frames(3)
			tests.check(not camp.seated, "Stand after resting")
			await story.close_shop()
			await story.use_compass(IslandScenery.FORGE)
			if not await story.until(func() -> bool: return story.map.dialog_manager.current_dialog is MagicForge, "Reach forge"):
				return
			var forge: MagicForge = story.map.dialog_manager.current_dialog as MagicForge
			await _load_forge(forge)
			tests.check(forge.action.disabled and not forge.message.text.is_empty(), "Missing ingredients stop crafting")
			await story.click(forge.back)
			await story.click(forge.exit)
			PD.campaign.ore = 9
			PD.campaign.essence = 9
			PD.restore(PD.serialize())
			tests.check(PD.campaign.ore == 9 and PD.campaign.essence == 9 and spell in PD.campaign.recipes, "Save restores recipes and materials")
			story.refresh_player()
			await story.use_compass(IslandScenery.FORGE)
			if not await story.until(func() -> bool: return story.map.dialog_manager.current_dialog is MagicForge, "Return to forge"):
				return
			forge = story.map.dialog_manager.current_dialog as MagicForge
			await _load_forge(forge)
			story.capture("unfilled")
			await story.click(forge.action)
			tests.check(forge.question == null and forge.action.text == "Ковать", "Autofill only lays out the materials")
			await story.click(forge.action)
			if not tests.check(forge.question != null, "First forging attempt starts"):
				return
			await story.until(func() -> bool: return not forge.answers[0].disabled, "First answer is ready")
			await story.click(forge.answers[forge.question.correct_slot])
			await story.until(func() -> bool: return not forge.answers[0].disabled, "Finish the first strike")
			await story.click(forge.back)
			await story.click(forge.exit)
			tests.check(PD.campaign.ore == 9 and PD.campaign.essence == 9 and spell not in PD.campaign.owned_skill_ids,
				"Cancelling after one strike leaves both materials and ownership untouched")
			await story.use_compass(IslandScenery.FORGE)
			if not await story.until(func() -> bool: return story.map.dialog_manager.current_dialog is MagicForge, "Reopen forge"):
				return
			forge = story.map.dialog_manager.current_dialog as MagicForge
			await _load_forge(forge)
			tests.check(forge.question == null and forge.sockets[0].available and forge.sockets[1].available,
				"Reopening starts with empty sockets")
			await story.click(forge.action)
			await story.click(forge.action)
			await _solve(forge)
			tests.check(PD.campaign.owned_skill_ids.count(spell) == 1 and PD.campaign.ore == 8
				and PD.campaign.essence < 9 and not forge.action.visible, "One spell crafted, duplicates unavailable")
			story.capture("spell")
			await story.click(forge.back)
		)
		await tests.it("spends earned coins on a weapon that strengthens the next battle", func() -> void:
			var first_enemy: EnemyData = StoryBattle.enemy(10)
			first_enemy.money_reward = 121
			var next_enemy: EnemyData = StoryBattle.enemy(24)
			next_enemy.money_reward = 31
			story.prepare_single_wave("forest_nouns", [first_enemy])
			story.prepare_single_wave("forest_adjectives", [next_enemy])
			PD.campaign.ore = 2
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
			tests.check(PD.campaign.ore == 3 and PD.campaign.essence == 1
				and not PD.campaign.owned_item_ids.has("rootbreaker"),
				"The monster drops ore and victory grants essence")
			story.capture("loot")
			var duplicate_payment: int = PD.claim_enemy_money(story.battle, "forest_nouns")
			tests.check(duplicate_payment == 0 and PD.player.money == 121,
				"Requesting the same enemy bounty again cannot pay twice")
			await story.return_to_map()
			tests.check(PD.player.money == 121, "Returning to the map does not pay the bounty again")
			await story.use_compass(IslandScenery.MERCHANT)
			if not await story.until(func() -> bool: return story.map.dialog_manager.current_dialog is Workshop, "Merchant opens recipes"):
				return
			var shop: Workshop = story.map.dialog_manager.current_dialog as Workshop
			await _choose(shop, shop.recipe_ids.find("rootbreaker"))
			await story.frames()
			story.capture("recipes")
			await story.click(shop.action)
			tests.check(PD.player.money == 61 and "rootbreaker" in PD.campaign.recipes
				and not PD.campaign.owned_item_ids.has("rootbreaker"), "Only the recipe is purchased")
			tests.check(shop.shelf.visible and "rootbreaker" not in shop.recipe_ids, "The purchased weapon recipe leaves the shelf")
			await story.click(shop.leave)
			await story.click(shop.exit)
			await story.open_shop()
			tests.check(not story.shop.item_groups.has_entry("rootbreaker"), "A recipe alone puts no weapon in the chest")
			await story.close_shop()
			await story.use_compass(IslandScenery.FORGE)
			if not await story.until(func() -> bool: return story.map.dialog_manager.current_dialog is MagicForge, "Forge opens"):
				return
			var forge: MagicForge = story.map.dialog_manager.current_dialog as MagicForge
			await _load_forge(forge, true)
			await story.frames()
			story.capture("forge")
			await story.drag(forge.sources[0], forge.sockets[1])
			tests.check(forge.sockets[1].available, "Ore cannot fill the essence socket")
			for i: int in 2:
				await story.drag(forge.sources[i], forge.sockets[i])
			tests.check(forge.action.text == "Ковать", "Both materials are in their matching sockets")
			story.capture("filled")
			await story.click(forge.action)
			await _solve(forge)
			tests.check(PD.campaign.ore == 0 and PD.campaign.essence == 0 and not PD.player.is_item_equipped("rootbreaker"),
				"Crafting spends materials and leaves equipment unchanged")
			await story.click(forge.back)
			await story.click(forge.exit)
			await story.open_shop()
			tests.check(story.shop.item_groups.has_entry("rootbreaker"), "The finished weapon appears in the chest")
			await story.select_item("rootbreaker")
			await story.click(story.shop.item_action)
			tests.check(PD.player.money == 61 and PD.campaign.owned_item_ids.count("rootbreaker") == 1
				and PD.player.is_item_equipped("rootbreaker"),
				"Equipping the crafted weapon is free")
			story.capture("earned-coins-purchase")
			await story.close_shop()
			await story.play_level("forest_adjectives")
			tests.check(story.battle.hit_damage() == 8 and PD.player.money == 61,
				"The next battle uses the purchased weapon and the remaining wallet")
			for answer: int in 3:
				await story.answer()
			tests.check(story.battle.enemy_health[0] == 0 and PD.player.money == 92
				and story.battle.enemy_money_earned == 31 and story.battle.enemy_money_claimed == 31,
				"The next defeated enemy adds only its 31-coin fixture bounty to the remaining coin")
			story.capture("journey-victory")
			await story.return_to_map()
			tests.check(PD.player.is_item_equipped("rootbreaker") and PD.player.money == 92,
				"The purchase and wallet survive scene changes without another payout")
		)

	)
	await tests.finish()


func _choose(shop: Workshop, index: int) -> void:
	await story.frames(5)
	await story.click_at(shop.area.screen_point(WalkArea.Place.SHELF))
	await story.until(func() -> bool: return shop.shelf.visible, "Walk to the shelf")
	await story.frames(3)
	tests.check(shop.shelf.visible and not shop.stage.visible, "The shelf appears before the recipe")
	story.capture("shelf")
	await story.click_at(shop.shelf.get_global_transform_with_canvas() * shop.shelf.scroll_center(index))
	tests.check(shop.stage.visible and not shop.shelf.visible, "Selecting a scroll opens its blueprint")


func _load_forge(forge: MagicForge, drag: bool = false) -> void:
	await story.frames(3)
	story.capture("hearth")
	await story.click_at(forge.area.screen_point(WalkArea.Place.HEARTH))
	await story.until(func() -> bool: return forge.selection.is_visible_in_tree(), "Walk to the hearth")
	await story.frames(3)
	tests.check(forge.selection.visible and not forge.materials.visible, "The hearth offers purchased recipes first")
	story.capture("patterns")
	if drag:
		await story.drag(forge.patterns[0], forge.ring)
	else:
		await story.click(forge.patterns[0])
	tests.check(forge.materials.visible and forge.art.visible, "Choosing the recipe shows its required materials")


func _solve(shop: MagicForge) -> void:
	if not tests.check(shop.question != null, "Forging starts with a question"):
		return
	var ore: int = PD.campaign.ore
	await story.until(func() -> bool: return not shop.answers[0].disabled, "Answers are ready")
	await story.click(shop.answers[(shop.question.correct_slot + 1) % 3])
	tests.check(PD.campaign.ore == ore and shop.question != null, "A mistake keeps the recipe and materials")
	for i: int in Crafting.REQUIRED_HITS:
		await story.until(func() -> bool: return not shop.answers[0].disabled, "Next strike is ready")
		story.capture("question" + str(i))
		await story.click(shop.answers[shop.question.correct_slot])
	await story.until(func() -> bool: return shop.equip.visible, "The last strike opens the equipment action")
