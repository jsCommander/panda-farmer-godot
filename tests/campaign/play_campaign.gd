extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await story.reset_case("select_level")
	await _check_select_level()
	await story.reset_case("locked_level")
	await _check_locked_level()
	await story.reset_case("open_shop")
	await _check_open_shop()
	await story.reset_case("try_item")
	await _check_try_item()
	await story.reset_case("buy_item")
	await _check_buy_item()
	await story.reset_case("locked_item")
	await _check_locked_item()
	await story.reset_case("insufficient_money")
	await _check_insufficient_money()
	await story.reset_case("reequip_owned_item")
	await _check_reequip_owned_item()
	await story.reset_case("assign_skill")
	await _check_assign_skill()
	await story.reset_case("buy_and_summon_pet")
	await _check_buy_and_summon_pet()
	await story.reset_case("start_selected_level")
	await _check_start_selected_level()
	await story.reset_case("complete_level")
	await _check_complete_level()
	await story.reset_case("unlock_reward")
	await _check_unlock_reward()
	await story.finish()


func _check_select_level() -> void:
	PD.campaign.level_ratings["forest_nouns"] = 1
	story.refresh_player()
	await story.open_map()
	await story.select_level("forest_adjectives")
	story.check(story.map_ui.level_card.level_title.text == "Большие и маленькие", "Card describes the selected lesson")
	story.check(not story.map_ui.level_card.play_button.disabled, "Selected available lesson can be started")
	story.check(PD.selected_level_id == "forest_adjectives", "Selection is not silently replaced with the first level")


func _check_locked_level() -> void:
	await story.open_map()
	var before: Dictionary = PD.serialize()
	await story.select_level("forest_adjectives")
	story.check(story.map_ui.level_card.play_button.disabled, "Unfinished prerequisite keeps Play disabled")
	story.check(story.map_ui.level_card.unlock_label.is_visible_in_tree()
		and story.map_ui.level_card.unlock_label.text.contains("Лесная тропинка"), "Card explains which lesson to complete")
	await story.click(story.map_ui.level_card.play_button)
	story.check(get_tree().current_scene == story.map and PD.serialize() == before, "Clicking disabled Play cannot start combat or change progress")


func _check_open_shop() -> void:
	await story.open_map()
	var before: Dictionary = PD.serialize()
	await story.open_shop()
	story.check(story.shop.get_node("%ItemGroups").get_child_count() > 0, "Shop displays its item catalog")
	story.check(get_tree().paused, "Shop owns modal input while it is open")
	await story.close_shop()
	story.check(PD.serialize() == before and get_tree().current_scene == story.map, "Browsing and closing the shop preserves the campaign")


func _check_try_item() -> void:
	PD.player.money = 100
	await story.open_map()
	var before: Dictionary = PD.serialize()
	await story.open_shop()
	await story.select_item("sword")
	var preview: EquipmentPreview = story.shop.get_node("%PandaPreview") as EquipmentPreview
	story.check(preview.rig.hand_item.texture == DR.items["sword"].texture, "Fitting shows the selected sword on the preview panda")
	story.check((story.shop.get_node("%ItemAttack") as Label).text == "+1", "Fitting shows the sword's strength bonus")
	story.check(PD.serialize() == before, "Fitting neither spends money nor buys or equips the sword")
	await story.close_shop()
	var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
	story.check(panda.rig.hand_item.texture == null, "Unpurchased fitting is not worn on the map")


func _check_buy_item() -> void:
	PD.player.money = 100
	await story.open_map()
	await story.open_shop()
	var tile: CatalogTile = await story.select_item("sword")
	var action: Button = story.shop.get_node("%ItemAction") as Button
	await story.click(action)
	story.check(PD.player.money == 35, "Buying the 65-coin sword from 100 coins leaves 35")
	story.check(PD.campaign.owned_item_ids.count("sword") == 1
		and PD.player.equipment_slot("hand").item_id == "sword", "Purchased sword is owned once and immediately equipped")
	story.check(action.text == "Снять" and tile.equipped_badge.visible, "Catalog updates to the equipped state")
	story.check(PD.effective_stats.strength == 6 and PD.effective_stats.max_health == 6, "Equipped sword changes real player stats")
	await story.close_shop()
	var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
	story.check(panda.rig.hand_item.texture == DR.items["sword"].texture, "Bought sword remains visible on the map panda")


func _check_locked_item() -> void:
	PD.player.money = 1000
	await story.open_map()
	var before: Dictionary = PD.serialize()
	await story.open_shop()
	await story.select_item("rootbreaker")
	var action: Button = story.shop.get_node("%ItemAction") as Button
	var explanation: Label = story.shop.get_node("%ItemDescription") as Label
	story.check(not action.is_visible_in_tree(), "Locked item offers no purchase action even with enough money")
	story.check(explanation.text.contains("2★") and explanation.text.contains("Лесная тропинка"), "Shop explains the exact unlock requirement")
	story.check(PD.serialize() == before, "Inspecting locked equipment changes neither wallet nor ownership")


func _check_insufficient_money() -> void:
	PD.player.money = 64
	await story.open_map()
	var before: Dictionary = PD.serialize()
	await story.open_shop()
	await story.select_item("sword")
	var action: Button = story.shop.get_node("%ItemAction") as Button
	story.check(action.disabled and action.tooltip_text == "Не хватает 1 монет", "One missing coin disables the purchase and explains why")
	await story.click(action)
	story.check(PD.serialize() == before, "Clicking the disabled purchase cannot spend money or acquire the sword")


func _check_reequip_owned_item() -> void:
	PD.campaign.owned_item_ids.append("sword")
	PD.player.equipment_slot("hand").item_id = "sword"
	story.refresh_player()
	await story.open_map()
	await story.open_shop()
	await story.select_item("sword")
	var action: Button = story.shop.get_node("%ItemAction") as Button
	await story.click(action)
	story.check(PD.player.equipment_slot("hand").item_id.is_empty() and PD.effective_stats.strength == 5, "Remove restores the unequipped stats")
	story.check(action.text == "Надеть" and not action.disabled, "Owned equipment can be worn with an empty wallet")
	await story.click(action)
	story.check(PD.player.equipment_slot("hand").item_id == "sword" and PD.effective_stats.strength == 6, "Wear restores the sword and its bonus")
	story.check(PD.player.money == 0 and PD.campaign.owned_item_ids.count("sword") == 1, "Reequipping does not charge or duplicate ownership")


func _check_assign_skill() -> void:
	PD.campaign.owned_skill_ids.append("lightning")
	await story.open_map()
	await story.open_shop()
	var tabs: TabContainer = story.shop.get_node("%Tabs") as TabContainer
	var tab_bar: TabBar = tabs.get_tab_bar()
	await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
	var loadout: SkillLoadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
	var attack_index: int = PD.player.skill_slots.find(PD.player.skill_slot("attack"))
	await story.click(loadout.slots[attack_index])
	await story.select_catalog_entry(loadout.skill_groups, loadout.catalog_scroll, "Молния")
	await story.click(loadout.skill_action)
	story.check(PD.player.skill_slot("attack").skill.id == "lightning" and PD.player.money == 0, "Assign selects the owned skill without a purchase")
	await story.close_shop()
	await story.select_level("forest_nouns")
	await story.play_selected()
	var card: BattleSkillCard = story.skill_card("attack")
	story.check(card.skill_icon.texture == DR.skills["lightning"].icon_texture, "Battle shows the skill chosen in the shop")


func _check_buy_and_summon_pet() -> void:
	PD.campaign.level_ratings["forest_math"] = 3
	PD.player.money = 90
	story.refresh_player()
	var skill: SkillData = DR.skills["summon_grove"]
	story.check(skill.display_name == "Помощник чащи" and skill.display_name == skill.pet.display_name
		and skill.has_effect(SkillEffectData.Kind.SUMMON),
		"The zone skill is named after its pet and identifies summoning through its effect kind")
	await story.open_map()
	await story.open_shop()
	var tabs: TabContainer = story.shop.get_node("%Tabs") as TabContainer
	var tab_bar: TabBar = tabs.get_tab_bar()
	await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
	var loadout: SkillLoadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
	var attack_index: int = PD.player.skill_slots.find(PD.player.skill_slot("attack"))
	await story.click(loadout.slots[attack_index])
	await story.select_catalog_entry(loadout.skill_groups, loadout.catalog_scroll, "Помощник чащи")
	story.check(loadout.skill_action.text == "Купить за 90" and not loadout.skill_action.disabled,
		"The renamed pet skill remains a normally priced zone unlock")
	await story.click(loadout.skill_action)
	story.check(PD.player.money == 0 and PD.campaign.owned_skill_ids.count("summon_grove") == 1
		and PD.player.skill_slot("attack").skill == skill,
		"Buying the pet skill charges its price and owns and assigns the persistent skill ID")
	await story.close_shop()
	await story.select_level("forest_nouns")
	await story.play_selected()
	for answer: int in 4:
		await story.answer()
	await story.use_skill("attack")
	story.check(story.battle.pet != null and story.battle.pet.health == 3
		and story.battle.pet.data == skill.pet.forms[0],
		"The purchased zone skill summons its embedded first form through the real battle control")


func _check_start_selected_level() -> void:
	PD.campaign.level_ratings["forest_nouns"] = 1
	story.refresh_player()
	await story.open_map()
	await story.select_level("forest_adjectives")
	await story.play_selected()
	story.check(story.battle.level_id == "forest_adjectives", "Play starts the selected lesson rather than the default lesson")
	story.check(story.battle_ui.prompt_label.text == story.battle.question.text
		and not story.battle_ui.prompt_label.text.is_empty(), "Battle presents its actual learning question")
	story.check(story.battle.player_health == 5 and story.battle.hit_damage() == 5, "Battle starts with the prepared player's stats")
	story.check(story.battle_ui.answers.buttons.size() == 3 and not story.battle_ui.answers.buttons[0].disabled, "Player can answer using the three visible controls")


func _check_complete_level() -> void:
	await story.open_map()
	await story.select_level("forest_nouns")
	await story.play_selected()
	await story.win_battle()
	var result: BattleResultDialog = story.result_dialog()
	story.check(result != null and result.stars.value == 3, "Winning with correct answers displays three stars")
	story.check(PD.campaign.level_ratings.get("forest_nouns") == 3
		and PD.campaign.is_level_unlocked("forest_adjectives"), "Victory records the rating and opens the next lesson")
	var earned: int = PD.player.money
	story.check(earned == story.battle.reward.money + story.battle.enemy_money_earned
		and earned > 0 and story.battle.reward.claimed, "Wallet receives the base reward and enemy bounties once")
	await story.return_to_map()
	await story.frames(12)
	story.check(PD.player.money == earned and story.marker("forest_nouns").rating.value == 3, "Returning to the map displays the result without paying it again")
	await story.select_level("forest_adjectives")
	story.check(not story.map_ui.level_card.play_button.disabled, "Next lesson is playable through its actual card")


func _check_unlock_reward() -> void:
	await story.open_map()
	await story.select_level("forest_nouns")
	await story.play_selected()
	await story.win_battle()
	await story.return_to_map()
	story.check(PD.campaign.is_content_unlocked(DR.items["rootbreaker"])
		and PD.campaign.is_content_unlocked(DR.skills["heavy_root"]), "Earned stars unlock the authored item and skill")
	story.check(not PD.campaign.owned_item_ids.has("rootbreaker")
		and not PD.campaign.owned_skill_ids.has("heavy_root"), "Unlocking does not grant a free purchase")
	await story.open_shop()
	await story.select_item("rootbreaker")
	var action: Button = story.shop.get_node("%ItemAction") as Button
	story.check(action.is_visible_in_tree() and not action.disabled and action.text == "Купить за 60", "Earned item is now purchasable in the real shop")
	var before: int = PD.player.money
	await story.click(action)
	story.check(PD.player.money == before - 60 and PD.player.equipment_slot("hand").item_id == "rootbreaker", "Unlocked equipment still requires its normal paid purchase")
