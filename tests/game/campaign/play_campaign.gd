extends Node

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var SD: GameSaveData = Services.require(Constants.SERVICE_SAVE_DATA) as GameSaveData
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var AM: GameAudioManager = Services.require(Constants.SERVICE_AUDIO) as GameAudioManager
@onready var story: ScenarioFixture = %Fixture
@onready var tests: TestSuite = story.tests

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await tests.describe("Campaign progression", func() -> void:
		await tests.it("loads only the selected battle theme and releases map music", func() -> void:
			var lesson: CampaignLevelData = PD.campaign.level_by_id("forest_nouns")
			var other: CampaignLevelData = PD.campaign.level_by_id("space_nouns")
			await story.open_map()
			var map_path: String = AM._active_music_player.stream.resource_path
			tests.check(map_path == Constants.WORLD_MAP.music_path, "The map plays its configured theme")
			tests.check(not ResourceLoader.has_cached(lesson.battle_music_path)
				and not ResourceLoader.has_cached(other.battle_music_path), "Browsing the map does not load battle tracks")
			await story.select_level("forest_nouns")
			await story.play_selected()
			tests.check(AM._active_music_player.playing
				and AM._active_music_player.stream.resource_path == lesson.battle_music_path,
				"The lesson plays its own theme")
			await story.until(func() -> bool: return AM._standby_music_player.stream == null,
				"Map music is released after fading out")
			await story.until(func() -> bool: return not ResourceLoader.has_cached(map_path),
				"The audio thread releases the previous scene's track")
			if other.battle_music_path != lesson.battle_music_path:
				tests.check(not ResourceLoader.has_cached(other.battle_music_path), "Unrelated themes stay unloaded")
		)

		await tests.it("keeps a special lesson theme on retry and releases it on return", func() -> void:
			var lesson: CampaignLevelData = StoryBattle.level([StoryBattle.wave([StoryBattle.enemy(1)])])
			var path: String = PD.campaign.level_by_id("space_nouns").battle_music_path
			lesson.battle_music_path = path
			await story.start_battle(lesson)
			tests.check(AM._active_music_player.stream.resource_path == path,
				"A standalone lesson plays the track assigned to its data")
			await story.answer()
			var playback: AudioStreamPlayback = AM._active_music_player.get_stream_playback()
			await story.click(story.result_dialog().retry_button)
			await story.battle_idle()
			tests.check(AM._active_music_player.get_stream_playback() == playback,
				"Retry keeps the same playback without restarting the song")
			playback = null
			await story.answer()
			await story.return_to_map()
			tests.check(AM._active_music_player.stream.resource_path == Constants.WORLD_MAP.music_path,
				"Returning restores map music")
			await story.until(func() -> bool: return not ResourceLoader.has_cached(path),
				"The battle theme leaves memory after returning to the map")
		)

		await tests.it("starts the selected unlocked lesson rather than the default", func() -> void:
			PD.campaign.level_ratings["forest_nouns"] = Constants.LevelState.COMPLETED
			var reward: SkillData = DR.level_by_id("forest_adjectives").reward as SkillData
			PD.campaign.owned_skill_ids.append(reward.id)
			story.refresh_player()
			await story.open_map()
			await story.select_level("forest_adjectives")
			tests.check(story.map_ui.level_card.level_title.text == "Большие и маленькие", "Card describes the selected lesson")
			tests.check(story.map_ui.level_card.play_button.is_visible_in_tree()
				and not story.map_ui.level_card.play_button.disabled
				and not story.map_ui.level_card.unlock_alert.visible,
				"Selected available lesson can be started without a prerequisite warning")
			tests.check(PD.selected_level_id == "forest_adjectives", "Selection is not silently replaced with the first level")
			tests.check(story.marker("forest_adjectives").state == Constants.LevelState.UNLOCKED
				and story.marker("forest_adjectives").accessibility_description == "Не пройден",
				"An available unplayed marker retains the gray result instead of looking completed")
			tests.check(story.marker("forest_nouns").state == Constants.LevelState.COMPLETED
				and story.marker("forest_nouns").accessibility_description == "Пройден",
				"Ordinary completion changes the marker to its green-rimmed result")
			var goal: LevelReward = story.map_ui.level_card.rewards.get_child(0) as LevelReward
			tests.check(goal.reward_name.text == reward.display_name
				and goal.artwork.material != LevelReward.CONCEALED
				and goal.get_child_count() == 2 and not goal.requirement.visible
				and not story.map_ui.level_card.best_result.visible,
				"The unplayed lesson shows its already-owned reward without a lock or a trophy")
			tests.check(goal.tooltip_text.is_empty() and story.map_ui.shop_button.tooltip_text.is_empty()
				and story.map_ui.codex_button.tooltip_text.is_empty()
				and story.map_ui.level_card.close_button.tooltip_text.is_empty(),
				"Map actions and the named level reward do not produce hover captions")
			tests.check(story.marker("forest_nouns").get_child_count() == 0
				and story.marker("forest_adjectives").get_child_count() == 0,
				"Map markers have no attached trophy, check, badge or backplate")
			await story.capture("level-gold-goal")
			await story.play_selected()
			tests.check(story.battle.level_id == "forest_adjectives", "Play starts the selected lesson rather than the default lesson")
			tests.check(story.battle_ui.prompt_label.text == story.battle.question.text
				and not story.battle_ui.prompt_label.text.is_empty(), "Battle presents its actual learning question")
			tests.check(story.battle.player_health == PD.effective_stats.max_health and story.battle.hit_damage() == 5, "Battle starts with the prepared player's stats")
			tests.check(story.battle_ui.answers.buttons.size() == 3 and not story.battle_ui.answers.buttons[0].disabled, "Player can answer using the three visible controls")
		)

		await tests.it("explains a missing prerequisite and refuses to start", func() -> void:
			await story.open_map()
			var before: Dictionary = PD.serialize()
			await story.select_level("forest_adjectives")
			tests.check(not story.map_ui.level_card.play_button.is_visible_in_tree()
				and story.map_ui.level_card.play_button.disabled, "An unfinished prerequisite replaces Play with the reason it is unavailable")
			tests.check(story.map_ui.level_card.unlock_alert.is_visible_in_tree()
				and story.map_ui.level_card.unlock_alert.kind == UIAlert.Kind.WARNING
				and story.map_ui.level_card.unlock_alert.message.contains("Лесная тропинка"), "A warning alert explains which lesson to complete")
			tests.check(story.marker("forest_adjectives").state == Constants.LevelState.LOCKED
				and story.marker("forest_adjectives").accessibility_description == "Закрыт"
				and not story.map_ui.level_card.best_result.visible,
				"A locked marker stays gray and locked without a completion badge or an empty trophy")
			await story.click(story.map_ui.level_card.unlock_alert)
			tests.check(get_tree().current_scene == story.map and PD.serialize() == before, "Clicking the prerequisite explanation cannot start combat or change progress")
		)

	)
	await tests.describe("Equipment purchases", func() -> void:
		await tests.it("lets the player browse and try equipment without changing the profile", func() -> void:
			story.prepare_profile(100, {"forest_nouns": Constants.LevelState.GOLD})
			await story.open_map()
			var before: Dictionary = PD.serialize()
			await story.open_shop()
			tests.check(get_tree().paused and story.shop.get_node("%ItemGroups").get_child_count() > 0,
				"The populated shop owns modal input while browsing")
			await story.select_item("rootbreaker")
			var preview: EquipmentPreview = story.shop.get_node("%PandaPreview") as EquipmentPreview
			tests.check(preview.rig.hand_item.texture == DR.item_by_id("rootbreaker").texture, "Fitting shows the selected club on the preview panda")
			tests.check((story.shop.get_node("%ItemAttack") as Label).text == "+3", "Fitting shows the warrior weapon's strength bonus")
			tests.check(PD.serialize() == before, "Fitting neither spends money nor buys or equips the weapon")
			await story.capture("equipment-separate-defenses")
			await story.close_shop()
			tests.check(PD.serialize() == before and get_tree().current_scene == story.map,
				"Closing a fitting visit preserves the campaign and returns to the map")
			var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
			tests.check(panda.rig.hand_item.texture == null, "Unpurchased fitting is not worn on the map")
		)

		await tests.it("charges the price once and equips the purchased weapon", func() -> void:
			story.prepare_profile(160, {"forest_nouns": Constants.LevelState.GOLD})
			await story.open_map()
			await story.open_shop()
			var tile: CatalogTile = await story.select_item("rootbreaker")
			var action: Button = story.shop.get_node("%ItemAction") as Button
			var description: Label = story.shop.get_node("%ItemDescription") as Label
			tests.check(description.is_visible_in_tree() and description.text.ends_with(DR.item_by_id("rootbreaker").description),
				"An unlocked item shows its description before purchase, not only after ownership")
			await story.click(action)
			tests.check(PD.player.money == 40, "Buying the computed 120-coin club from 160 coins leaves 40")
			tests.check(PD.campaign.owned_item_ids.count("rootbreaker") == 1
				and PD.player.equipment_slot("hand").item_id == "rootbreaker", "Purchased weapon is owned once and immediately equipped")
			tests.check(action.text == "Снять" and tile.equipped_badge.visible, "Catalog updates to the equipped state")
			tests.check(PD.effective_stats.strength == 8 and PD.effective_stats.max_health == PD.player.max_health, "The warrior weapon adds strength, not health or free defense")
			await story.close_shop()
			var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
			tests.check(panda.rig.hand_item.texture == DR.item_by_id("rootbreaker").texture, "Bought weapon remains visible on the map panda")
		)

		await tests.it("does not sell a locked reward even with enough coins", func() -> void:
			PD.player.money = 1000
			await story.open_map()
			var before: Dictionary = PD.serialize()
			await story.open_shop()
			await story.select_item("rootbreaker")
			var action: Button = story.shop.get_node("%ItemAction") as Button
			var explanation: Label = story.shop.get_node("%ItemDescription") as Label
			tests.check(not action.is_visible_in_tree(), "Locked item offers no purchase action even with enough money")
			tests.check(explanation.text.contains("кубок") and explanation.text.contains("85%") and explanation.text.contains("Лесная тропинка"), "Shop explains the exact trophy requirement")
			tests.check(PD.serialize() == before, "Inspecting locked equipment changes neither wallet nor ownership")
		)

		await tests.it("refuses a purchase when one coin is missing", func() -> void:
			story.prepare_profile(119, {"forest_nouns": Constants.LevelState.GOLD})
			await story.open_map()
			var before: Dictionary = PD.serialize()
			await story.open_shop()
			await story.select_item("rootbreaker")
			var action: Button = story.shop.get_node("%ItemAction") as Button
			tests.check(action.disabled and action.text == "Купить за 120" and action.tooltip_text.is_empty()
				and action.accessibility_description == "Не хватает 1 монет",
				"One missing coin disables the priced purchase without a hover popup and retains its accessible explanation")
			await story.click(action)
			tests.check(PD.serialize() == before, "Clicking the disabled purchase cannot spend money or acquire the club")
		)

		await tests.it("removes and wears owned equipment with an empty wallet", func() -> void:
			PD.campaign.owned_item_ids.append("rootbreaker")
			PD.player.equipment_slot("hand").item_id = "rootbreaker"
			story.refresh_player()
			await story.open_map()
			await story.open_shop()
			await story.select_item("rootbreaker")
			var action: Button = story.shop.get_node("%ItemAction") as Button
			await story.click(action)
			tests.check(PD.player.equipment_slot("hand").item_id.is_empty() and PD.effective_stats.strength == 5, "Remove restores the unequipped stats")
			tests.check(action.text == "Надеть" and not action.disabled, "Owned equipment can be worn with an empty wallet")
			await story.click(action)
			tests.check(PD.player.equipment_slot("hand").item_id == "rootbreaker" and PD.effective_stats.strength == 8, "Wear restores the club and its bonus")
			tests.check(PD.player.money == 0 and PD.campaign.owned_item_ids.count("rootbreaker") == 1, "Reequipping does not charge or duplicate ownership")
		)

	)
	await tests.describe("Pet progression", func() -> void:
		await tests.it("skips a companion reward on an island without pets", func() -> void:
			story.prepare_single_wave("computer_boss", [StoryBattle.enemy(15)])
			var companion_id: String = "computer_claude"
			var gold_reward: SkillData = DR.skill_by_id("computer_backup")
			for level: CampaignLevelData in DR.campaign_template().all_levels():
				if level.id != "computer_boss":
					PD.campaign.level_ratings[level.id] = Constants.LevelState.COMPLETED
			PD.campaign.visited_zone_ids = DR.zone_ids()
			PD.campaign.pending_zone_reveal_ids.clear()
			story.refresh_player()
			await story.open_map()
			var loadout: SkillLoadout = await story.open_skill_shop("tactic")
			tests.check(not loadout.skill_catalog.has_entry(companion_id)
				and not PD.campaign.unlocked_skill_ids.has(companion_id),
				"A new collection does not offer a companion from a skipped island")
			await story.close_shop()
			await story.play_level("computer_boss")
			await story.answer(false)
			for answer: int in 3:
				await story.answer()
			var result: BattleResultDialog = story.result_dialog()
			tests.check(story.battle.state == Constants.BattleState.VICTORY
				and PD.campaign.level_ratings["computer_boss"] == Constants.LevelState.COMPLETED
				and not PD.campaign.unlocked_skill_ids.has(companion_id) and not PD.campaign.is_content_unlocked(gold_reward),
				"An ordinary boss victory advances the island without opening a companion or the gold-only support")
			tests.check(result.achievement.modulate != Color.WHITE and result.rewards_section.is_visible_in_tree()
				and result.reward_card.is_visible_in_tree()
				and result.reward.reward_name.text == gold_reward.display_name
				and result.reward.artwork.material == LevelReward.CONCEALED and result.reward.requirement.visible,
				"The result has no companion row and keeps the separate gold support concealed")
			tests.check(not result.level_gains.is_visible_in_tree(),
				"Without Library equipment, the result has rewards but no progression section")
			tests.check(result.panel.get_global_rect().encloses(result.reward.get_global_rect())
				and result.panel.get_global_rect().encloses(result.continue_button.get_global_rect()),
				"The single reward and continue control fit inside the result card")
			await story.capture("skipped-island-boss-reward")
			await story.return_to_map()
			await story.select_level("computer_boss")
			var card: LevelReward = story.map_ui.level_card.rewards.get_child(0) as LevelReward
			tests.check(story.map_ui.level_card.rewards.get_child_count() == 1
				and card.reward_name.text == gold_reward.display_name and card.artwork.material == LevelReward.CONCEALED,
				"The map offers only the gold support, without a companion from the skipped island")
			await story.click(story.map_ui.level_card.close_button)
			loadout = await story.open_skill_shop("tactic")
			tests.check(not loadout.skill_catalog.has_entry(companion_id)
				and not PD.campaign.owned_skill_ids.has(companion_id),
				"Finishing the skipped island does not add a new companion to its shop or ownership")
			await story.close_shop()
			PD.restore(PD.serialize())
			tests.check(not PD.campaign.unlocked_skill_ids.has(companion_id) and not PD.campaign.owned_skill_ids.has(companion_id),
				"Restoring a skipped-island victory does not turn its removed companion into a free starter")
		)

		await tests.it("removes a retired companion from an old save without losing current pets", func() -> void:
			var retired_id: String = "district_yard_pigeon"
			var companion: SkillData = DR.skill_by_id("summoner_first_helper")
			var saved: Dictionary = PD.serialize()
			saved.player.money = 321
			saved.campaign.owned_skill_ids.append_array([retired_id, companion.id])
			saved.campaign.unlocked_skill_ids.append_array([retired_id, companion.id])
			saved.campaign.level_ratings = {"district_verbs": Constants.LevelState.GOLD}
			for slot: Dictionary in saved.player.skill_slots:
				if slot.slot_id == "tactic":
					slot.skill_id = retired_id
			story.save_fixture()
			tests.check(SD.save_data(saved) == OK, "Write the old paid and equipped companion only to an isolated save fixture")
			var restored: Dictionary = SD.load_data()
			SD.enabled = false
			PD.restore(restored)
			tests.check(not PD.campaign.owned_skill_ids.has(retired_id)
				and not PD.campaign.unlocked_skill_ids.has(retired_id) and PD.player.skill_slot("tactic").skill == null,
				"Loading removes retired pet ownership, unlock and assignment even after earning gold on its former island")
			tests.check(PD.campaign.owned_skill_ids.has(companion.id) and PD.campaign.is_content_unlocked(companion)
				and PD.player.money == 321 and PD.campaign.level_ratings["district_verbs"] == Constants.LevelState.GOLD,
				"Current pet purchases, money and level progress survive without granting replacement pets")
			await story.open_map()
			var loadout: SkillLoadout = await story.open_skill_shop("tactic")
			tests.check(not loadout.skill_catalog.has_entry(retired_id) and loadout.skill_catalog.has_entry(companion.id),
				"The restored pet collection hides the retired companion but still offers the purchased current one")
			await story.select_skill(loadout, companion.display_name)
			await story.apply_skill(loadout)
			tests.check(PD.player.skill_slot("tactic").skill == companion and PD.player.money == 321,
				"The remaining purchased pet can be assigned through the real control without another payment")
			await story.capture("retired-companion-removed")
			await story.close_shop()
			SD.enabled = true
			tests.check(SD.save_data(PD.serialize()) == OK, "Persist the cleaned profile only in the same fixture")
			restored = SD.load_data()
			SD.enabled = false
			PD.restore(restored)
			tests.check(not PD.campaign.owned_skill_ids.has(retired_id) and not PD.campaign.unlocked_skill_ids.has(retired_id)
				and PD.player.skill_slot("tactic").skill == companion and PD.player.money == 321,
				"A second disk load does not resurrect the removed pet or lose the current assignment")
		)

		await tests.it("advances on ordinary victory and opens the first pet only after gold", func() -> void:
			story.prepare_single_wave("forest_quiz", [StoryBattle.enemy(15)])
			PD.player.money = 198
			var summon: SkillData = DR.skill_by_id("summoner_first_helper")
			tests.check(PD.player.skill_slot("tactic").skill == null
				and PD.player.skill_slot("support").skill == DR.skill_by_id("common_heal")
				and PD.campaign.owned_skill_ids.has("common_heal")
				and not PD.campaign.owned_skill_ids.has(summon.id)
				and not PD.campaign.is_content_unlocked(summon),
				"The new profile has its starting healing support but no pet ownership or assignment")
			PD.campaign.level_ratings["forest_nouns"] = Constants.LevelState.COMPLETED
			PD.campaign.level_ratings["forest_adjectives"] = Constants.LevelState.GOLD
			PD.campaign.level_ratings["forest_verbs"] = Constants.LevelState.COMPLETED
			PD.campaign.level_ratings["forest_math"] = Constants.LevelState.COMPLETED
			story.refresh_player()
			await story.open_map()
			var before: Dictionary = PD.serialize()
			await story.open_shop()
			var tabs: TabContainer = story.shop.get_node("%Tabs") as TabContainer
			var tab_bar: TabBar = tabs.get_tab_bar()
			await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
			var loadout: SkillLoadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
			await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("support"))])
			await story.select_skill(loadout, DR.skill_by_id("common_heal").display_name)
			tests.check(loadout.skill_stats.is_visible_in_tree() and loadout.skill_stats.get_child_count() == 1,
				"The owned starting support shows its real healing effect")
			await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("tactic"))])
			await story.select_skill(loadout, DR.skill_by_id("summoner_first_helper").display_name)
			tests.check(not loadout.skill_action.is_visible_in_tree()
				and not loadout.skill_stats.visible and loadout.skill_stats.get_child_count() == 0
				and loadout.skill_behavior.text.contains("кубок") and loadout.skill_behavior.text.contains("85%")
				and loadout.skill_behavior.text.contains("Секреты леса")
				and PD.serialize() == before,
				"The locked summon shows its level requirement without an effects block or placeholder")
			await story.capture("locked-summon-without-effects")
			await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("support"))])
			await story.select_skill(loadout, DR.skill_by_id("common_heal").display_name)
			tests.check(loadout.skill_stats.is_visible_in_tree() and loadout.skill_stats.get_child_count() == 1,
				"Returning to an available skill restores its effect cards after the locked selection")
			await story.close_shop()
			await story.play_level("forest_quiz")
			await story.answer(false)
			for answer: int in 3:
				await story.answer()
			tests.check(story.battle.waves_completed == 1 and story.battle.state == Constants.BattleState.VICTORY,
				"Three correct answers after one mistake finish the short lesson without gold")
			var ordinary: BattleResultDialog = story.result_dialog()
			await story.until(func() -> bool: return is_equal_approx(ordinary.accuracy_bar.value, 0.75),
				"The victory meter stops at the actual accuracy")
			tests.check(ordinary.achievement.modulate != Color.WHITE
				and ordinary.reward.artwork.material == LevelReward.CONCEALED
				and ordinary.answer_stats.text == "Верные ответы: 3 из 4"
				and ordinary.answer_stats.get_global_rect().end.y <= ordinary.accuracy_bar.get_global_rect().position.y
				and ordinary.gold_threshold.text == "85%"
				and (ordinary.get_node("%RewardsTitle") as Label).text == "Награды"
				and ordinary.reward.requirement.visible
				and ordinary.reward.requirement_label.text == "Нужен кубок"
				and is_equal_approx(ordinary.panel.size.x, 760.0),
				"An ordinary victory keeps the trophy dim and the reward concealed")
			await story.capture("ordinary-victory")
			await story.return_to_map()
			tests.check(PD.campaign.level_ratings["forest_quiz"] == Constants.LevelState.COMPLETED
				and PD.campaign.is_level_unlocked("forest_gaps") and not PD.campaign.is_content_unlocked(summon)
				and story.marker("forest_quiz").state == Constants.LevelState.COMPLETED,
				"An ordinary victory opens the next lesson and gives its marker a green rim, but keeps the reward locked")
			await story.capture("ordinary-completion-green")
			await story.select_level("forest_quiz")
			tests.check(not story.map_ui.level_card.best_result.is_visible_in_tree()
				and (story.map_ui.level_card.rewards.get_child(0) as LevelReward).artwork.material == LevelReward.CONCEALED,
				"An ordinary completion keeps the reward concealed without a completion badge on the card")
			await story.capture("ordinary-completion-concealed-reward")
			await story.play_selected()
			for answer: int in 3:
				await story.answer()
			var result: BattleResultDialog = story.result_dialog()
			var reward_card: LevelReward = result.reward
			await story.until(func() -> bool:
				return result.accuracy_bar.value > 0.0 and result.accuracy_bar.value < BattleBalance.GOLD_ACCURACY,
				"The meter visibly fills before reaching the trophy")
			tests.check(result.achievement.modulate != Color.WHITE and reward_card.artwork.material != null,
				"Before the threshold the trophy is dim and the newly earned reward is a silhouette")
			await story.capture("victory-meter-filling")
			await story.until(func() -> bool: return result.achievement.modulate.r > 1.0,
				"Crossing the gold mark lights the trophy")
			tests.check(result.accuracy_bar.value >= BattleBalance.GOLD_ACCURACY and reward_card.artwork.material != null,
				"The trophy lights at the threshold before the new reward is revealed")
			await story.capture("victory-trophy-flash")
			await story.until(func() -> bool: return reward_card.artwork.material == null,
				"The newly earned reward resolves to its full-color illustration")
			tests.check(result.answer_stats.text == "Верные ответы: 3 из 3"
				and is_equal_approx(result.accuracy_bar.value, 1.0)
				and result.achievement.trophy.is_visible_in_tree() and result.achievement.modulate == Color.WHITE
				and not reward_card.requirement.visible
				and reward_card.reward_name.text == DR.skill_by_id("summoner_first_helper").display_name
				and reward_card.tooltip_text.is_empty() and result.achievement.tooltip_text.is_empty(),
				"Victory shows the ruby trophy, actual answer result and a reward illustration with its name, without shop text")
			tests.check(result.reward_card.get_global_rect().encloses(reward_card.get_global_rect())
				and reward_card.get_global_rect().encloses(reward_card.reward_name.get_global_rect()),
				"The named opening fits inside its result card without clipping")
			await story.capture("ruby-trophy-victory")
			await story.return_to_map()
			tests.check(PD.campaign.level_ratings["forest_quiz"] == Constants.LevelState.GOLD
				and PD.campaign.is_content_unlocked(summon)
				and not PD.campaign.is_content_unlocked(DR.item_by_id("shepherd_hood"))
				and not PD.campaign.owned_skill_ids.has(summon.id)
				and PD.player.skill_slot("tactic").skill == null
				and story.marker("forest_quiz").state == Constants.LevelState.GOLD
				and story.marker("forest_quiz").accessibility_description == "Пройден на золото",
				"Gold replaces the green map rim with gold and unlocks only the lesson's summon, without ownership")
			await story.select_level("forest_quiz")
			tests.check(not story.map_ui.level_card.best_result.caption.visible and story.map_ui.level_card.best_result.trophy.visible,
				"The level card names gold explicitly, independently of the icon's colors")
			reward_card = story.map_ui.level_card.rewards.get_child(0) as LevelReward
			tests.check(reward_card.reward_name.text == DR.skill_by_id("summoner_first_helper").display_name
				and reward_card.artwork.material == null
				and reward_card.get_child_count() == 2
				and story.marker("forest_quiz").get_child_count() == 0,
				"The map keeps its gold ring and shows only the revealed reward illustration and name in the card")
			await story.capture("gold-level-card")
			await story.click(story.map_ui.level_card.close_button)
			await story.capture("map-completion-rings")
			await story.open_shop()
			tabs = story.shop.get_node("%Tabs") as TabContainer
			tab_bar = tabs.get_tab_bar()
			await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
			loadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
			await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("tactic"))])
			await story.select_skill(loadout, DR.skill_by_id("summoner_first_helper").display_name)
			tests.check(loadout.skill_action.is_visible_in_tree() and not loadout.skill_action.disabled
				and loadout.skill_action.text == "Купить за %d" % summon.price
				and loadout.skill_description.description.is_visible_in_tree()
				and not loadout.skill_description.description.text.is_empty()
				and not loadout.skill_stats.visible and loadout.skill_stats.get_child_count() == 0
				and loadout.pet_skill_description.is_visible_in_tree()
				and loadout.pet_skill_description.title.text == summon.pet.actor.skills[0].display_name
				and loadout.pet_skill_description.skill_stats.get_child_count() == summon.pet.actor.skills[0].effects.size(),
				"After the level reward, the summon reveals its description, pet action and purchase price")
			await story.capture("unlocked-summon-effects")
			loadout.skill_scroll.ensure_control_visible(loadout.skill_action)
			await story.frames()
			await story.capture("unlocked-summon-purchase")
			var money: int = PD.player.money
			var previous_attack: SkillData = PD.player.skill_slot("attack").skill
			await story.apply_skill(loadout)
			tests.check(PD.campaign.owned_skill_ids.count(summon.id) == 1
				and PD.player.skill_slot("tactic").skill == summon
				and PD.player.skill_slot("attack").skill == previous_attack
				and PD.player.money == money - summon.price,
				"Buying the unlocked summon spends its computed price once without changing the attacking skill")
			await story.close_shop()
		)

		await tests.it("charges a summon independently from its pet enhancement", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50)])
			var skill: SkillData = StoryBattle.attacking_summon(DR.skill_by_id("summoner_first_helper"))
			var boost: SkillData = StorySkills.pet_boost_attack()
			PD.campaign.owned_skill_ids.append_array([skill.id, boost.id])
			PD.player.skill_slot("tactic").skill = skill
			PD.player.skill_slot("attack").skill = boost
			story.refresh_player()
			await story.open_map()
			await story.play_level("forest_nouns")
			for answer: int in 3:
				await story.answer()
			tests.check(story.skill_card("tactic").disabled and not story.skill_card("attack").disabled,
				"The summon needs a fourth correct answer while its separate enhancement is already charged")
			await story.answer()
			await story.use_skill("tactic")
			tests.check(story.battle.pet != null and story.battle.pet.health == story.battle.pet.data.max_health
				and story.battle.pet.data.id == skill.pet.actor.id,
				"The charged summon creates the selected companion at full health")
			var summoned: BattleCombatantState = story.battle.pet.snapshot()
			await story.use_skill("attack")
			tests.check(story.battle.pet != null
				and story.battle.pet.stat_value(Constants.CombatStat.STRENGTH) > summoned.stat_value(Constants.CombatStat.STRENGTH)
				and story.battle.pet.stat_value(Constants.CombatStat.MAGIC) == summoned.stat_value(Constants.CombatStat.MAGIC)
				and story.battle.pet.health == summoned.health and story.battle.pet.data.id == summoned.data.id,
				"After summoning, the independently charged attack buffs that living pet without replacing the summon")
		)

		await tests.it("keeps pet stats independent of equipped panda stats", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(200)])
			var item: ItemData = DR.item_by_id("ocean_summoning_shell").duplicate() as ItemData
			item.health_bonus = 7
			item.strength_bonus = 4
			item.magic_bonus = 5
			item.physical_defense_bonus = 6
			item.magic_defense_bonus = 9
			story.prepare_item(item)
			PD.player.magic = 4
			PD.player.max_health = 10
			PD.player.strength = 5
			PD.player.physical_defense = 2
			PD.player.magic_defense = 3
			PD.campaign.owned_item_ids.append(item.id)
			PD.player.skill_slot("tactic").skill = StoryBattle.attacking_summon(DR.skill_by_id("summoner_first_helper"))
			PD.campaign.owned_skill_ids.append("summoner_first_helper")
			story.refresh_player()
			await story.open_map()
			await story.open_shop()
			await story.select_item(item.id)
			var action: Button = story.shop.get_node("%ItemAction") as Button
			tests.check(PD.effective_stats.magic == 4, "Previewing an owned item does not equip its intellect bonus")
			await story.click(action)
			tests.check(PD.player.equipment_slot("hand").item_id == item.id and PD.effective_stats.magic == 9,
				"Equipping the fixture item adds its five intellect to the owner's four")
			await story.close_shop()
			await story.play_level("forest_nouns")
			for answer: int in 4:
				await story.answer()
			await story.use_skill("tactic")
			tests.check(story.battle.pet != null and story.battle.pet.health == 11
				and story.battle.pet.stat_value(Constants.CombatStat.STRENGTH) == 3.0
				and story.battle.pet.stat_value(Constants.CombatStat.MAGIC) == 4.0
				and story.battle.pet.stat_value(Constants.CombatStat.PHYSICAL_DEFENSE) == 2.0
				and story.battle.pet.stat_value(Constants.CombatStat.MAGIC_DEFENSE) == 1.0,
				"Equipping bonuses to all five panda stats does not change the fixture pet's own 11/3/4/2/1 stats")
			await story.capture("magic-equipment-pet")
		)

	)
	await tests.describe("Island persistence", func() -> void:
		await tests.it("opens the next island once and remembers its acknowledged appearance", func() -> void:
			var requested_zones: Array[String] = []
			var record_request: Callable = func(zone: ZoneData) -> void: requested_zones.append(zone.id)
			SB.zone_reveal_requested.connect(record_request)
			for level: CampaignLevelData in DR.zone_by_id("forest").levels:
				if not level.is_boss:
					PD.campaign.level_ratings[level.id] = Constants.LevelState.COMPLETED
			story.prepare_single_wave("forest_boss", [StoryBattle.enemy(5)])
			story.refresh_player()
			await story.open_map()
			var next: LevelMarker = story.marker("robots_nouns")
			tests.check(not next.visible and not PD.campaign.is_level_unlocked("robots_nouns"),
				"Completing ordinary lessons alone does not expose the next island")
			await _pan_map_to(next.get_global_rect().get_center())
			await story.click_at(next.get_global_transform_with_canvas() * (next.size * 0.5))
			tests.check(story.map_ui.is_level_preview_visible() and not story.map_ui.level_card.play_button.visible
				and story.map_ui.level_card.unlock_alert.is_visible_in_tree()
				and story.map_ui.level_card.unlock_alert.kind == UIAlert.Kind.WARNING
				and story.map_ui.level_card.unlock_alert.title == "Остров закрыт"
				and story.map_ui.level_card.unlock_alert.message.contains("6/7"),
				"Clicking a concealed island explains the unfinished zone instead of offering Play")
			await story.capture("next-island-locked")
			await story.select_level("forest_boss")
			var save_path: String = story.save_fixture()
			await story.play_selected()
			await story.answer()
			var pending_save: Dictionary = SD.load_data()
			tests.check(PD.campaign.pending_zone_reveal_ids == ["robots"]
				and pending_save.campaign.pending_zone_reveal_ids == ["robots"],
				"The real victory persists exactly one newly unlocked island before leaving the battle")
			tests.check(requested_zones.is_empty(), "A victory queues the unlock without requesting a map animation inside the battle")
			await story.return_to_map(false)
			var island: MapIsland = story.map_canvas.get_node("Robots") as MapIsland
			tests.check(not story.marker("robots_nouns").visible and not story.map_ui.actions.visible,
				"The new island is concealed and controls are withheld until its appearance finishes")
			await story.until(func() -> bool: return story.map_ui.actions.visible,
				"Opening finishes and restores map control")
			tests.check(requested_zones == ["robots"], "The map requests the new island exactly once")
			tests.check(PD.campaign.pending_zone_reveal_ids.is_empty()
				and SD.load_data().campaign.pending_zone_reveal_ids.is_empty(),
				"Finishing the appearance acknowledges it in the isolated save")
			await story.select_level("robots_nouns")
			tests.check(PD.campaign.level_ratings["forest_boss"] == Constants.LevelState.GOLD and story.marker("robots_nouns").visible
				and not story.map_ui.level_card.play_button.disabled,
				"Finishing the zone opens the next island through the actual result and map controls")
			await story.capture("next-island-unlocked")
			await story.open_shop()
			await story.close_shop()
			tests.check(not save_path.is_empty(), "Reveal persistence used an explicitly isolated fixture")
			var restored: Dictionary = SD.load_data()
			SD.enabled = false
			SD.save_path = SD.SAVE_PATH
			await story.reset()
			PD.restore(restored)
			await story.open_map()
			island = story.map_canvas.get_node("Robots") as MapIsland
			tests.check(PD.campaign.pending_zone_reveal_ids.is_empty() and island.reveal_material.get_shader_parameter("reveal_progress") == 1.0
				and story.marker("robots_nouns").visible and story.map_ui.actions.visible and requested_zones == ["robots"],
				"Reloading the acknowledged unlock keeps the island visible without replaying its cinematic")
			SB.zone_reveal_requested.disconnect(record_request)
		)

		await tests.it("resumes an interrupted appearance without granting rewards again", func() -> void:
			for level: CampaignLevelData in DR.zone_by_id("forest").levels:
				PD.campaign.level_ratings[level.id] = Constants.LevelState.GOLD
			PD.campaign.pending_zone_reveal_ids.assign(["robots"])
			story.refresh_player()
			var pending_save: Dictionary = PD.serialize()
			var requested_zones: Array[String] = []
			var record_request: Callable = func(zone: ZoneData) -> void: requested_zones.append(zone.id)
			SB.zone_reveal_requested.connect(record_request)
			PD.restore(pending_save)
			await story.open_map(false)
			var island: MapIsland = story.map_canvas.get_node("Robots") as MapIsland
			await story.until(func() -> bool: return island.island_visual.scale != Vector2.ONE,
				"An unacknowledged saved unlock starts its appearance on a fresh map")
			tests.check(PD.campaign.pending_zone_reveal_ids == ["robots"] and not story.map_ui.actions.visible,
				"An in-progress appearance is not acknowledged early")
			await story.reset()
			tests.check(not AM.is_sfx_playing(Constants.Sfx.MAGIC)
				and not AM.is_sfx_playing(Constants.Sfx.COMPLETE),
				"Removing a map during its cinematic releases both island sounds")
			PD.restore(pending_save)
			await story.open_map()
			tests.check(PD.campaign.pending_zone_reveal_ids.is_empty() and story.marker("robots_nouns").visible
				and PD.player.money == pending_save.player.money and PD.campaign.level_ratings["forest_boss"] == Constants.LevelState.GOLD
				and requested_zones == ["robots", "robots"],
				"An interrupted appearance completes on reload without granting rewards again")
			SB.zone_reveal_requested.disconnect(record_request)
		)

	)
	await tests.finish()


func _pan_map_to(point: Vector2) -> void:
	var camera: MapCamera = story.map.get_node("%MapCamera") as MapCamera
	var event: InputEventPanGesture = InputEventPanGesture.new()
	event.position = get_viewport().get_visible_rect().size * 0.5
	event.delta = (point - camera.get_screen_center_position()) * camera.zoom / camera.scroll_step
	get_viewport().push_input(event, true)
	await story.frames()
