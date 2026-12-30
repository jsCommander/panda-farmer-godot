extends Node

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var SD: GameSaveData = Services.require(Constants.SERVICE_SAVE_DATA) as GameSaveData
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var story: ScenarioFixture = %Fixture
@onready var tests: TestSuite = story.tests

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	var restore_fixture_path: String = ""
	var restore_question_id: String = ""
	var restore_topic_id: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--restore-learning-fixture="):
			restore_fixture_path = argument.trim_prefix("--restore-learning-fixture=")
		elif argument.begins_with("--question-id="):
			restore_question_id = argument.trim_prefix("--question-id=")
		elif argument.begins_with("--topic-id="):
			restore_topic_id = argument.trim_prefix("--topic-id=")
	if not restore_fixture_path.is_empty():
		await tests.describe("Learning persistence", func() -> void:
			await tests.it("restores answer history in a fresh process", func() -> void:
				var fixture_path_argument: String = restore_fixture_path
				var fixture_topic_id_argument: String = restore_topic_id
				var fixture_question_id_argument: String = restore_question_id
				var topic: LearningTopic = DR.topic_by_id(fixture_topic_id_argument)
				var allowed: String = ProjectSettings.globalize_path("res://temp/ui-review/save-fixtures/")
				if not tests.check(fixture_path_argument.begins_with(allowed) and fixture_path_argument.get_file().begins_with("story_")
					and fixture_path_argument.simplify_path() == fixture_path_argument and topic != null
					and topic.has_question(fixture_question_id_argument), "Child reads only an explicit isolated learning fixture"):
					return
				PD.restore(SD.read_progress_file(fixture_path_argument))
				tests.check(PD.player.question_progress.has(fixture_question_id_argument) and PD.player.question_progress[fixture_question_id_argument].shown_count == 1
					and PD.player.question_progress[fixture_question_id_argument].correct_count == 0
					and PD.player.question_progress[fixture_question_id_argument].last_checked_at > 0, "A fresh process retains the missed check, not a successful correction")
				await story.open_map()
				await story.select_level("forest_nouns")
				tests.check(_card_topic() == "Лесная тропинка"
					and DR.level_by_id("forest_nouns").topic.id == fixture_topic_id_argument,
					"A fresh process shows the same fixed level topic despite its restored answer history")
				await story.click(story.map_ui.level_card.close_button)
				await story.click(story.map_ui.codex_button)
				var codex: BaseDialog = story.map.dialog_manager.current_dialog
				if tests.check(codex != null, "A fresh process can open the codex with restored learning history"):
					await _select_tab(codex.get_node("%Tabs") as TabContainer, 1)
					var row: LearningTopicRow = _topic_row(codex, fixture_topic_id_argument)
					tests.check(row.answers.text == "0 из 1 (0%)",
						"The codex restores the missed first attempt without counting retries")
					await story.click(codex.get_node("%CloseButton") as Button)
			)

		)
		await tests.finish()
		return
	await tests.describe("Time Library", func() -> void:
		await tests.it("unlocks the Keeper and earns experience by winning the last hall", func() -> void:
			var path: String = story.save_fixture()
			var ratings: Dictionary[String, Constants.LevelState] = {}
			for level: CampaignLevelData in PD.campaign.all_levels():
				ratings[level.id] = Constants.LevelState.COMPLETED
			story.prepare_profile(0, ratings)
			var item: ItemData = DR.item_by_id("library_scythe")
			var basic_attack: SkillData = item.basic_attack
			PD.player.skill_experience[basic_attack.id] = 39
			var unused: SkillData = DR.skill_by_id("library_seal_break")
			var unassigned: SkillData = DR.skill_by_id("library_mage_attack")
			PD.campaign.owned_skill_ids.append(unused.id)
			PD.player.skill_slot("card_1").skill = unused
			PD.campaign.owned_item_ids.append(item.id)
			PD.player.equipment_slot("hand").item_id = item.id

			PD.player.equipment_experience[item.id] = 9
			PD.player.strength = 30
			story.refresh_player()
			PD.ensure_library()
			var halls: Array[CampaignLevelData] = PD.campaign.library_zone.levels.slice(0, -1)
			var last_guard: int = CampaignData.LIEUTENANTS - 1
			var hall_id: String = halls[last_guard].id
			for level: CampaignLevelData in halls:
				if level.id != hall_id:
					PD.campaign.level_ratings[level.id] = Constants.LevelState.COMPLETED
			StoryBattle.set_waves(PD.campaign.level_by_id(hall_id),
				[StoryBattle.wave([StoryBattle.enemy(8), StoryBattle.enemy(8)])])
			PD.visit_level(CampaignData.LIBRARY_ENTRY_ID)
			await story.open_map()
			await story.select_level(CampaignData.LIBRARY_KEEPER_ID)
			var locked: LevelMarker = story.marker(CampaignData.LIBRARY_KEEPER_ID)
			tests.check(locked.state == Constants.LevelState.LOCKED and not story.map_ui.level_card.play_button.visible,
				"The Keeper cannot be challenged before the last hall is cleared")
			await story.click(story.map_ui.level_card.close_button)
			var boss_id: String = PD.campaign.library_boss_ids()[last_guard]
			var original: CampaignLevelData = DR.level_by_id(boss_id)
			await story.select_level(hall_id)
			tests.check(story.map_ui.level_card.learning_title.text.contains(PD.campaign.zone_for_level(boss_id).display_name),
				"The hall previews the island whose material the player will review")
			await story.play_selected()
			var first_hall: BattleLevel = story.battle
			if not is_instance_valid(first_hall):
				return
			var reviewed: Dictionary[LearningQuestion, LearningTopic] = PD.campaign.learning_questions(original)
			tests.check(not reviewed.is_empty() and first_hall.question_pool.has_all(reviewed.keys())
				and first_hall.question_pool == PD.campaign.learning_questions(halls[0]),
				"The Library shares a pool across halls including the original island's vocabulary")
			await story.answer(false)
			await story.answer()
			tests.check(PD.player.equipment_experience[item.id] == 9,
				"Defeating one enemy does not grant equipment XP before the battle is won")
			await story.answer()
			var ordinary: BattleResultDialog = first_hall.dialog_manager.current_dialog as BattleResultDialog
			if not tests.check(ordinary != null and ordinary.title_label.text == "Победа!" and not ordinary.reward.visible,
					"A hall victory does not grant a Keeper item"):
				return
			tests.check(ordinary.level_gains.is_visible_in_tree() and ordinary.level_gains.entries.get_child_count() == 2,
				"Victory shows experience for equipment and the used card")
			var without_gold: Dictionary = SD.read_progress_file(path)
			var reloaded: PlayerData = DR.data.player.create_state()
			var restored_campaign: CampaignData = DR.data.campaign.create_state()
			restored_campaign.learning_course = PD.campaign.learning_course
			restored_campaign.restore(without_gold.campaign, DR.data.items, DR.data.skills, reloaded, DR.enemy_ids())
			reloaded.restore(without_gold.player, restored_campaign, DR.data.items, DR.data.skills)
			tests.check(restored_campaign.level_state(hall_id) == Constants.LevelState.COMPLETED
				and reloaded.equipment_experience.get(item.id, 0) == 10 and reloaded.equipment_level(item.id) == 2,
				"Winning the hall saves exactly one equipment XP across both enemy defeats and levels the item")
			tests.check(restored_campaign.last_level_id == hall_id and not without_gold.campaign.level_ratings.has(hall_id),
				"The shared map selection is restored with the hall result stored in the Library section")
			tests.check(reloaded.weapon_attack(DR.data.items) == item.basic_attack
				and not restored_campaign.is_content_unlocked(basic_attack)
				and reloaded.skill_experience.get(basic_attack.id, 0) == 41 and reloaded.skill_level(basic_attack) == 2,
				"Ordinary attacks also earn experience from correct answers and level up at their own threshold")
			tests.check(reloaded.skill_experience.get(unused.id, 0) == 0
				and reloaded.skill_experience.get(unassigned.id, 0) == 0,
				"Neither an unused equipped card nor an unequipped card gains XP")
			var equipment_gain: ExperienceGain = ordinary.level_gains.entries.get_child(0) as ExperienceGain
			if not await story.until(func() -> bool:
				return equipment_gain.level_label.text == "Ур. 2 · Опыт: 0/10" and equipment_gain.progress.value == 0.0,
				"The experience bar fills and rolls over to the next item level"):
				return
			story.capture("time-library-hall-experience")
			await story.click(ordinary.continue_button)
			if not await story.until(func() -> bool: return get_tree().current_scene is WorldMap, "Ordinary victory returns to the island"):
				return
			story.map = get_tree().current_scene as WorldMap
			story.map_ui = story.map.map_ui
			story.map_canvas = story.map.map_canvas
			tests.check(story.marker(CampaignData.LIBRARY_KEEPER_ID).state == Constants.LevelState.UNLOCKED,
				"Clearing the last hall unlocks the Keeper even without gold")
		)
		await tests.it("unlocks only one hidden reward after defeating the Keeper without gold", func() -> void:
			var path: String = story.save_fixture()
			var ratings: Dictionary[String, Constants.LevelState] = {}
			for level: CampaignLevelData in PD.campaign.all_levels():
				ratings[level.id] = Constants.LevelState.COMPLETED
			var balance_before: int = 10000
			story.prepare_profile(balance_before, ratings)
			PD.campaign.merchant_rescued = true
			PD.campaign.ship_level = CampaignData.REPAIRED_SHIP_LEVEL
			var lunar: SkillData = DR.skill_by_id("library_owl")
			var solar: SkillData = DR.skill_by_id("library_bookmark")
			tests.check(not PD.campaign.is_content_unlocked(lunar) and not PD.campaign.is_content_unlocked(solar),
				"Opening the Library leaves both pets locked")
			for id: String in CampaignData.LIBRARY_TEMPLATE.equipment_reward_ids:
				PD.campaign.unlocked_item_ids.append(id)
			for id: String in CampaignData.LIBRARY_TEMPLATE.skill_reward_ids:
				if id != lunar.id and id != solar.id:
					PD.campaign.unlocked_skill_ids.append(id)
			PD.campaign.library_difficulty = 10
			var equipped: ItemData = DR.item_by_id("library_scythe")
			PD.campaign.owned_item_ids.append(equipped.id)
			PD.player.equipment_slot("hand").item_id = equipped.id
			PD.player.equipment_experience[equipped.id] = 4
			var attack: SkillData = equipped.basic_attack

			PD.player.skill_experience[attack.id] = 25
			var owned_before: Array[String] = PD.campaign.owned_item_ids.duplicate()
			var owned_skills_before: Array[String] = PD.campaign.owned_skill_ids.duplicate()
			PD.player.strength = 900
			PD.player.magic = 900
			PD.player.max_health = 900
			story.refresh_player()
			var unlocked_before: Array[String] = PD.campaign.unlocked_item_ids.duplicate()
			var unlocked_skills_before: Array[String] = PD.campaign.unlocked_skill_ids.duplicate()
			PD.ensure_library()
			var first_bosses: Array[String] = PD.campaign.library_boss_ids()
			for level: CampaignLevelData in PD.campaign.library_zone.levels.slice(0, -1):
				PD.campaign.level_ratings[level.id] = Constants.LevelState.GOLD
			PD.visit_level(CampaignData.LIBRARY_ENTRY_ID)
			await story.open_map()
			await story.select_level(CampaignData.LIBRARY_KEEPER_ID)
			if not tests.check(story.map_ui.level_card.play_button.visible,
					"The player can challenge the Keeper from the island"):
				return
			var preview: MapLevelCard = story.map_ui.level_card
			var keeper_level: CampaignLevelData = PD.campaign.level_by_id(CampaignData.LIBRARY_KEEPER_ID)
			var preview_topic: LearningTopic = keeper_level.topic
			tests.check(preview.learning_summary.is_visible_in_tree() and preview.learning_summary.text == preview_topic.description
				and preview.topic_tags.is_visible_in_tree(),
				"The Keeper's level card shows the current question format and its tags")
			var planned: SkillData = keeper_level.reward as SkillData
			if not tests.check(planned == lunar or planned == solar, "The Keeper can offer one of the still-locked pets"):
				return
			var remaining: SkillData = solar if planned == lunar else lunar
			var saved_before: Dictionary = SD.read_progress_file(path)
			var reloaded: PlayerData = DR.data.player.create_state()
			var restored_campaign: CampaignData = DR.data.campaign.create_state()
			restored_campaign.learning_course = PD.campaign.learning_course
			restored_campaign.restore(saved_before.campaign, DR.data.items, DR.data.skills, reloaded, DR.enemy_ids())
			tests.check(restored_campaign.level_by_id(CampaignData.LIBRARY_KEEPER_ID).reward == planned
				and restored_campaign.library_boss_ids() == first_bosses and not unlocked_skills_before.has(planned.id),
				"The cycle's locked reward is already fixed in the saved profile before combat")
			var legacy_campaign: Dictionary = saved_before.campaign.duplicate(true)
			legacy_campaign.erase("time_library")
			restored_campaign.restore(legacy_campaign, DR.data.items, DR.data.skills, reloaded, DR.enemy_ids(),
				{"difficulty": 10, "bosses": first_bosses, "keeper_reward_id": planned.id,
					"cleared": first_bosses, "gold": first_bosses})
			tests.check(restored_campaign.level_state(CampaignData.LIBRARY_KEEPER_ID) == Constants.LevelState.UNLOCKED
				and restored_campaign.level_by_id(CampaignData.LIBRARY_KEEPER_ID).reward == planned,
				"Older saves keep their hall progress and planned reward")
			if not tests.check(preview.rewards.is_visible_in_tree() and preview.rewards.get_child_count() == 1,
					"The Keeper's level card shows one hidden reward"):
				return
			var hidden_reward: LevelReward = preview.rewards.get_child(0) as LevelReward
			tests.check(hidden_reward.artwork.material == LevelReward.CONCEALED
				and hidden_reward.artwork.texture == planned.icon_texture and hidden_reward.reward_name.text == planned.display_name,
				"The Keeper previews a silhouette and name like other campaign rewards")
			story.capture("time-library-hidden-reward")
			await story.play_selected()
			var battle: BattleLevel = story.battle
			if not is_instance_valid(battle):
				return
			var greeting: DialoguePanel = battle.dialog_manager.current_dialog as DialoguePanel
			if not tests.check(greeting != null and (greeting.get_node("%Message") as RichTextLabel).text.begins_with("Ха-ха-ха!"),
					"The Keeper speaks before the first question"):
				return
			var greeting_portrait: Texture2D = greeting.medallion.portrait.texture
			var greeting_text: RichTextLabel = greeting.get_node("%Message") as RichTextLabel
			tests.check(greeting_text.visible_characters >= 0
				and greeting_text.visible_characters < greeting_text.get_total_character_count(),
				"The first line begins partially hidden")
			if not await story.until(func() -> bool: return greeting_text.visible_characters == -1,
					"The greeting types itself out without additional input"):
				return
			story.capture("time-library-keeper-greeting")
			await story.click_at(Vector2(100, 100))
			tests.check(greeting_text.text.contains("силу знаний")
				and greeting.medallion.portrait.texture != greeting_portrait,
				"The next line changes the Keeper's expression")
			var touch: InputEventScreenTouch = InputEventScreenTouch.new()
			touch.position = Vector2(100, 100)
			touch.pressed = true
			get_viewport().push_input(touch, true)
			var emulated_click: InputEventMouseButton = InputEventMouseButton.new()
			emulated_click.device = InputEvent.DEVICE_ID_EMULATION
			emulated_click.position = touch.position
			emulated_click.button_index = MOUSE_BUTTON_LEFT
			emulated_click.pressed = true
			get_viewport().push_input(emulated_click, true)
			touch.pressed = false
			get_viewport().push_input(touch, true)
			emulated_click.pressed = false
			get_viewport().push_input(emulated_click, true)
			tests.check(greeting_text.visible_characters == -1 and battle.dialog_manager.current_dialog == greeting,
				"A tap during typing reveals the line once, even with an emulated click")
			await story.frames()
			story.capture("time-library-keeper-challenge")
			var enter: InputEventKey = InputEventKey.new()
			enter.keycode = KEY_ENTER
			enter.pressed = true
			enter.echo = true
			get_viewport().push_input(enter, true)
			tests.check(battle.dialog_manager.current_dialog == greeting and get_tree().paused,
				"Held Enter does not dismiss the last line or resume combat")
			enter.echo = false
			get_viewport().push_input(enter, true)
			enter.pressed = false
			get_viewport().push_input(enter, true)
			await story.frames()
			tests.check(not battle.dialog_manager.is_open and not get_tree().paused,
				"A fresh Enter press dismisses the last line and resumes combat")
			tests.check(battle.question_pool.values().has(preview_topic)
				and battle.question_pool.get(battle.question) == battle.question_topic(),
				"The Keeper draws from the island pool including the previewed topic")
			story.capture("time-library-keeper-battle")
			await story.answer(false)
			for phase: int in [1, 2]:
				for turn: int in 15:
					story.press(story.battle_ui.answers.buttons[battle.correct_slot])
					if not await story.until(func() -> bool:
						return battle.dialog_manager.is_open or battle.state == Constants.BattleState.AWAITING_ANSWER,
						"The attack finishes or starts the next conversation"):
						return
					if battle.dialog_manager.is_open:
						break
				if not await story.until(func() -> bool: return battle.dialog_manager.current_dialog is DialoguePanel,
						"The Keeper pauses before transforming"):
					return
				var exchange: DialoguePanel = battle.dialog_manager.current_dialog as DialoguePanel
				var incoming: BattleWaveData = battle.waves[phase]
				tests.check(exchange.message.text == incoming.boss_line and get_tree().paused
					and battle.state == Constants.BattleState.RESOLVING and not PD.campaign.is_content_unlocked(planned),
					"Dialogue holds the next form and the reward")
				await story.click_at(Vector2(100, 100))
				story.capture("keeper-transition-%d" % phase)
				await story.click_at(Vector2(100, 100))
				tests.check(exchange.message.text == incoming.panda_reply, "Panda replies before combat resumes")
				await story.click_at(Vector2(100, 100))
				await story.click_at(Vector2(100, 100))
				await story.battle_idle()
				tests.check(battle.enemy_data(Constants.FORM_ACTOR_SLOT) == incoming.boss()
					and battle.state == Constants.BattleState.AWAITING_ANSWER, "The next form joins the same battle")
			await story.answer()
			tests.check(battle.waves_completed == 3 and battle.state == Constants.BattleState.VICTORY,
				"Only the last Keeper form finishes the encounter")
			var rewind: BaseDialog = battle.dialog_manager.current_dialog
			if not tests.check(rewind != null and (rewind.get_node("%Message") as RichTextLabel).text.begins_with("Тише."),
					"Breaking the Keeper's defense opens his rewind dialogue"):
				return
			var rewind_text: RichTextLabel = rewind.get_node("%Message") as RichTextLabel
			if not await story.until(func() -> bool: return rewind_text.visible_characters == -1,
					"The Keeper's first rewind line types itself out"):
				return
			story.capture("time-library-keeper-hush")
			await story.click_at(Vector2(100, 100))
			await story.click_at(Vector2(100, 100))
			tests.check(rewind_text.text.contains("Я — само время.") and rewind_text.visible_characters == -1,
				"The Keeper reveals his last line before the rewind")
			story.capture("time-library-rewind")
			var saved: Dictionary = SD.read_progress_file(path)
			var new_unlocks: Array[String] = PD.campaign.unlocked_skill_ids.filter(
				func(id: String) -> bool: return not unlocked_skills_before.has(id))
			if not tests.check(new_unlocks == [planned.id] and planned.id in saved.campaign.unlocked_skill_ids
					and PD.campaign.unlocked_item_ids == unlocked_before and PD.campaign.owned_item_ids == owned_before
					and PD.campaign.owned_skill_ids == owned_skills_before
					and PD.player.money == balance_before and saved.campaign.time_library.difficulty == 11,
					"An ordinary Keeper victory saves exactly one shop unlock without granting or charging for the reward"):
				return
			tests.check(saved.campaign.time_library.level_ratings.is_empty()
				and PD.campaign.library_boss_ids().any(
				func(id: String) -> bool: return not first_bosses.has(id)), "Rewind resets the island and changes its boss roster")
			var reloaded_save: Dictionary = SaveMigration.migrate_save(saved, reloaded, restored_campaign,
				DR.data.skills, DR.data.items, DR.enemy_ids())
			restored_campaign.restore(reloaded_save.campaign, DR.data.items, DR.data.skills, reloaded, DR.enemy_ids())
			tests.check(restored_campaign.is_content_unlocked(planned) and not restored_campaign.is_content_unlocked(remaining)
				and restored_campaign.level_by_id(CampaignData.LIBRARY_KEEPER_ID).reward == remaining,
				"The earned unlock survives reload and the next cycle offers the remaining reward")
			await story.click_at(Vector2(100, 100))
			if not await story.until(func() -> bool:
				return battle.dialog_manager.current_dialog is BattleResultDialog, "The rewind leads to the standard victory screen"):
				return
			var result: BattleResultDialog = battle.dialog_manager.current_dialog as BattleResultDialog
			tests.check(not battle.enemies[Constants.FORM_ACTOR_SLOT].is_visible_in_tree(), "The Keeper disappears after the rewind")
			tests.check(battle.reward.rating == Constants.LevelState.COMPLETED and result.reward.visible
				and result.reward.artwork.texture == planned.icon_texture and result.reward.reward_name.text == planned.display_name
				and not result.retry_button.visible, "The victory screen reveals the exact pet chosen at the start of the cycle")
			if not tests.check(result.level_gains.entries.get_child_count() == 2,
					"Progression lists the equipped item and used skill, without listing the unlocked item as owned"):
				return
			var equipment_gain: ExperienceGain = result.level_gains.entries.get_child(0) as ExperienceGain
			var skill_gain: ExperienceGain = result.level_gains.entries.get_child(1) as ExperienceGain
			if not await story.until(func() -> bool:
				return equipment_gain.progress.value == 5.0 and equipment_gain.previous_progress.value == 4.0 \
					and result.reward.artwork.material == null \
					and skill_gain.progress.value == PD.player.skill_experience[attack.id] % attack.experience_per_level(),
				"The item is revealed and both experience bars fill to the earned totals"):
				return
			story.capture("time-library-keeper-reward")
			await story.click(result.continue_button)
			if not await story.until(func() -> bool: return get_tree().current_scene is WorldMap, "The rewind returns the panda to the map"):
				return
			story.map = get_tree().current_scene as WorldMap
			story.map_ui = story.map.map_ui
			tests.check(PD.campaign.last_level_id == CampaignData.LIBRARY_ENTRY_ID, "The Keeper sends the panda off the island")
			story.map_canvas = story.map.map_canvas
			await story.sail_to(PD.campaign.library_zone)
			await story.use_compass(IslandScenery.MERCHANT)
			if not await story.until(func() -> bool: return story.map.dialog_manager.current_dialog is Workshop,
					"Visit the Library merchant after the rewind"):
				return
			var shop: Workshop = story.map.dialog_manager.current_dialog as Workshop
			await story.walk_to(shop.area, WalkArea.Place.SHELF)
			await story.until(func() -> bool: return shop.shelf.visible, "Visit the Library shelf")
			await story.frames(3)
			var index: int = shop.recipe_ids.find(planned.id)
			if not tests.check(index >= 0, "The merchant offers the revealed pet recipe"):
				return
			await story.click_at(shop.shelf.get_global_transform_with_canvas() * shop.shelf.scroll_center(index))
			story.capture("time-library-revealed-pet-shop")
			await story.click(shop.action)
			tests.check(planned.id in PD.campaign.recipes and not PD.player.is_skill_equipped(planned.id)
				and PD.player.money == balance_before - Crafting.price(planned), "Buying the recipe leaves crafting to the forge")
			var completed_collection: Dictionary = saved.campaign.duplicate(true)
			completed_collection.unlocked_skill_ids.append(remaining.id)
			restored_campaign.restore(completed_collection, DR.data.items, DR.data.skills, reloaded, DR.enemy_ids())
			tests.check(restored_campaign.level_by_id(CampaignData.LIBRARY_KEEPER_ID).reward == null
				and restored_campaign.serialize().time_library.keeper_reward_id.is_empty(),
				"The Keeper has no repeat reward once the whole collection is unlocked")
		)
	)
	await tests.describe("Learning history", func() -> void:
		await tests.it("records the first mistake but not its correction and survives defeat", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(20, 12)])
			var path: String = story.save_fixture()
			var prepared: LearningTopic = DR.level_by_id("forest_nouns").topic
			tests.check(prepared == DR.topic_by_id("forest_nouns"),
				"The noun level explicitly assigns its learning topic in its resource")
			await story.open_map()
			await story.select_level("forest_nouns")
			tests.check(story.map_ui.level_card.learning_summary.text == prepared.description
				and _card_topic() == prepared.title, "The level card previews the exact prepared topic and its content description")
			tests.check(PD.player.topic_last_practiced_at.is_empty(), "Opening a topic card is not practice")
			await story.play_selected()
			tests.check(story.battle.question_topic() == prepared, "Starting the battle uses the topic assigned to its level and shown on its card")
			var question: LearningQuestion = story.battle.question
			var original_options: Array[String] = story.battle.options.duplicate()
			var wrong_slot: int = (story.battle.correct_slot + 1) % 3
			var saved_text: String = FileAccess.get_file_as_string(path)
			story.press(story.battle_ui.answers.buttons[wrong_slot])
			tests.check(story.battle_ui.prompt_label.text == question.text
				and story.battle_ui.answers.buttons[story.battle.correct_slot].modulate == Color.WHITE,
				"A mistake marks only the selected option without showing or highlighting the correct answer")
			var saved: Dictionary = SD.read_progress_file(path)
			tests.check(story.battle.state == Constants.BattleState.RESOLVING
				and saved.player.question_progress.is_empty() and PD.player.question_progress.is_empty()
				and saved.player.topic_last_practiced_at.is_empty() and PD.player.topic_last_practiced_at.is_empty()
				and FileAccess.get_file_as_string(path) == saved_text,
				"An answer changes neither the player history nor the save file while the battle is running")
			var local: Dictionary = story.battle.get_learning_progress()
			var checked_at: int = local.question_progress[question.id].last_checked_at
			tests.check(checked_at > 0 and local.question_progress[question.id].shown_count == 1
				and local.question_progress[question.id].correct_count == 0
				and local.topic_last_practiced_at[prepared.id] == checked_at,
				"The picker alone records the failed check and its source-topic practice date")
			SB.answer_selected.emit(wrong_slot)
			tests.check(story.battle.get_learning_progress().question_progress[question.id].shown_count == 1
				and FileAccess.get_file_as_string(path) == saved_text, "Duplicate answer input during playback cannot record another answer")
			await story.battle_idle()
			tests.check(story.battle.question == question
				and story.battle.options == original_options and story.battle_ui.prompt_label.text == question.text
				and story.battle_ui.answers.buttons[story.battle.correct_slot].modulate == Color.WHITE,
				"A mistake keeps the same question and options for another attempt without revealing the answer")
			tests.check(story.battle_ui.prompt_label.tooltip_text.is_empty(),
				"The active question does not cover the battlefield with a learning-history hover popup")
			story.capture("learning-retry")
			await story.answer()
			local = story.battle.get_learning_progress()
			tests.check(story.battle.question != question and local.question_progress[question.id].shown_count == 1
				and local.question_progress[question.id].correct_count == 0
				and local.question_progress[question.id].last_checked_at == checked_at
				and PD.player.question_progress.is_empty() and SD.read_progress_file(path).player.question_progress.is_empty(),
				"A successful retry advances locally without replacing the failed first attempt or saving unfinished learning")
			var before_restart: Dictionary = PD.player.serialize()
			await _pause_action("RestartButton")
			await story.battle_idle()
			tests.check(PD.player.serialize() == before_restart and story.battle.get_learning_progress().question_progress.is_empty(),
				"Restarting an unfinished battle discards its local answers and starts from the last saved history")
			tests.check(story.battle.question_topic() == prepared,
				"Restarting an unfinished battle keeps its level's assigned topic")
			var missed: LearningQuestion = story.battle.question
			var missed_topic: LearningTopic = story.battle.question_topic()
			var actions: int = 0
			while story.battle.state == Constants.BattleState.AWAITING_ANSWER and actions < 10:
				await story.answer(false)
				actions += 1
			tests.check(story.battle.state == Constants.BattleState.DEFEAT
				and PD.player.question_progress[missed.id].shown_count == 1
				and PD.player.question_progress[missed.id].correct_count == 0
				and PD.player.question_progress.size() == 1,
				"Defeat applies the picker's final history once, without the discarded attempt or corrections")
			tests.check(story.battle.level_data.topic == prepared,
				"Defeat never changes the level's assigned topic")
			tests.check(not SD.read_progress_file(path).player.has("next_topic_id")
				and not SD.read_progress_file(path).campaign.has("current_zone_id"),
				"Fixed topic assignments require no next-topic or current-zone fields in the save")
			var restored: PlayerData = PlayerData.new()
			restored.restore(SD.read_progress_file(path).player, PD.campaign, DR.data.items, DR.data.skills)
			tests.check(restored.serialize().question_progress == PD.player.serialize().question_progress
				and restored.topic_last_practiced_at == PD.player.topic_last_practiced_at,
				"The saved final history restores with exactly the same counters and practice dates")
			SD.enabled = false
			var output: Array[String] = []
			var exit_code: int = OS.execute(OS.get_executable_path(), PackedStringArray([
				"--headless", "--quit-after", "6000", "--path", ProjectSettings.globalize_path("res://"),
				"res://tests/game/campaign/practice_learning.tscn", "--", "--test-profile",
				"--restore-learning-fixture=" + path, "--topic-id=" + missed_topic.id, "--question-id=" + missed.id]), output, true)
			for line: String in output:
				print(line)
			tests.check(exit_code == 0 and str(output).contains("PASS practice_learning"),
				"A fresh process restores the history saved at battle completion")
			var before_retry: Dictionary = PD.player.serialize()
			await story.click(story.result_dialog().retry_button)
			await story.battle_idle()
			tests.check(PD.player.serialize() == before_retry and story.battle.question_topic() == prepared,
				"Retrying after defeat preserves history and uses the same assigned topic")
		)

		await tests.it("preserves correct answer history after victory", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(10)])
			var other: LearningTopic = DR.topic_by_id("space_nouns")
			_seed(other, other.questions[0], 10, 8, 100)
			await story.open_map()
			await story.play_level("forest_nouns")
			var before: Dictionary = PD.player.serialize()
			await story.answer()
			tests.check(PD.player.serialize().question_progress == before.question_progress
				and PD.player.topic_last_practiced_at == before.topic_last_practiced_at,
				"Correct answers also remain local until the battle finishes")
			await story.answer()
			tests.check(story.battle.waves_completed == 1 and story.battle.state == Constants.BattleState.VICTORY,
				"The second correct answer finishes the single wave before learning history is committed")
			var expected: PlayerData = PlayerData.new()
			expected.set_learning_progress(story.battle.get_learning_progress())
			tests.check(PD.player.serialize().question_progress == expected.serialize().question_progress
				and PD.player.topic_last_practiced_at == expected.topic_last_practiced_at
				and PD.player.question_progress[other.questions[0].id].shown_count == 10
				and PD.player.question_progress[other.questions[0].id].correct_count == 8
				and PD.player.topic_last_practiced_at[other.id] == 100,
				"Victory applies the complete picker result and preserves unrelated pre-battle history")
		)

		await tests.it("keeps answered questions when leaving an unfinished battle", func() -> void:
			var prepared: LearningTopic = DR.level_by_id("forest_nouns").topic
			await story.open_map()
			await story.play_level("forest_nouns")
			await story.answer(false)
			tests.check(not story.battle.get_learning_progress().question_progress.is_empty()
				and PD.player.question_progress.is_empty(), "An unfinished battle has local answers but no committed history")
			await _pause_action("MapButton")
			await story.until(func() -> bool:
				return get_tree().current_scene is BaseLevel and not (get_tree().current_scene as BaseLevel).in_battle,
				"The pause menu returns from the unfinished battle to the map")
			tests.check(PD.player.question_progress.is_empty() and PD.player.topic_last_practiced_at.is_empty(),
				"Leaving an unfinished battle discards its answers instead of committing its progress")
			story.map = get_tree().current_scene as WorldMap
			story.map_ui = story.map.ui as MapUI
			story.map_canvas = story.map.map_canvas
			await story.select_level("forest_nouns")
			tests.check(_card_topic() == prepared.title,
				"Returning after an unfinished exit shows the level's same assigned topic")
		)

	)
	await tests.describe("Topic practice", func() -> void:
		await tests.it("starts English with individual words and later combines familiar vocabulary", func() -> void:
			var prepared: Dictionary = PD.serialize()
			for id: String in ["forest_nouns", "forest_adjectives", "forest_verbs", "forest_math",
				"forest_quiz", "forest_gaps", "forest_boss", "robots_nouns", "robots_adjectives",
				"robots_verbs", "robots_math", "robots_quiz"]:
				prepared.campaign.level_ratings[id] = Constants.LevelState.COMPLETED
			PD.restore(prepared)
			for id: String in ["forest_adjectives", "robots_gaps"]:
				story.prepare_single_wave(id, [StoryBattle.enemy(1)])
			await story.open_map()
			await story.play_level("forest_adjectives")
			for button: Button in story.battle_ui.answers.buttons:
				tests.check(button.text.split(" ", false).size() == 1,
					"The first English island asks for one word, not a combination containing unknown words")
			story.capture("english-individual-words")
			await story.answer()
			await story.return_to_map()
			await story.select_level("robots_gaps")
			var topic: LearningTopic = DR.level_by_id("robots_gaps").topic
			tests.check(story.map_ui.level_card.level_title.text == topic.title
				and story.map_ui.level_card.learning_summary.text == topic.description,
				"The combination lesson's card describes its actual learning task")
			story.capture("english-familiar-combinations-card")
			await story.play_selected()
			for button: Button in story.battle_ui.answers.buttons:
				tests.check(button.text.split(" ", false).size() == 2,
					"The later English lesson combines a familiar adjective and noun")
			story.capture("english-familiar-combinations")
			await story.answer()
			tests.check(PD.campaign.level_state("robots_gaps") == Constants.LevelState.GOLD,
				"The real combination answer completes the lesson and preserves its normal trophy progression")
		)

		await tests.it("shows practice feedback on the selected topic card", func() -> void:
			var topic: LearningTopic = DR.topic_by_id("forest_nouns")
			var now: int = int(Time.get_unix_time_from_system())
			_seed(topic, topic.questions[0], 10, 8, now - 8 * 86400)
			PD.campaign.level_ratings["forest_nouns"] = Constants.LevelState.COMPLETED
			await story.open_map()
			await story.select_level("forest_nouns")
			var card: MapLevelCard = story.map_ui.level_card
			var prepared: LearningTopic = DR.level_by_id("forest_nouns").topic
			tests.check(card.learning_summary.text == prepared.description and _card_topic() == prepared.title,
				"The card shows the level's assigned lesson instead of a generic zone label")
			tests.check(card.level_title.text == prepared.title and not card.learning_title.visible,
				"A topic matching the level title appears once in the heading, not again in a separate topic line")
			tests.check(_card_tags() == PackedStringArray(["Существительные"]),
				"The prepared noun topic has separate subject and part-of-speech badges")
			tests.check(card.best_result.value == Constants.LevelState.COMPLETED, "Learning history does not turn an ordinary completion into a trophy")
			story.capture("learning-topic-progress")
			await story.click(card.close_button)
			await story.select_level("forest_adjectives")
			var adjectives: LearningTopic = DR.level_by_id("forest_adjectives").topic
			tests.check(_card_topic() == adjectives.title and card.learning_summary.text == adjectives.description,
				"Choosing the adjective level switches the card to that level's own topic")
			tests.check(_card_tags() == PackedStringArray(["Прилагательные"]),
				"The adjective level shows adjective badges rather than the previous noun topic's badges")
			_check_card_layout()
			story.capture("learning-topic-card")
			story.refresh_player()
			await story.frames()
			tests.check(_card_topic() == adjectives.title,
				"A profile notification cannot replace the selected level's topic")
			await story.click(card.close_button)
			await story.select_level("forest_verbs")
			var verbs: LearningTopic = DR.level_by_id("forest_verbs").topic
			tests.check(card.learning_summary.is_visible_in_tree() and card.learning_summary.text == verbs.description
				and _card_topic() == verbs.title
				and card.topic_tags.is_visible_in_tree() and _card_tags() == PackedStringArray(["Глаголы"])
				and not card.play_button.is_visible_in_tree() and card.unlock_alert.is_visible_in_tree(),
				"A locked lesson retains its full topic details and badges, replacing only Play with its prerequisite")
		)

		await tests.it("shows topic progress in the codex without changing it", func() -> void:
			var topic: LearningTopic = DR.topic_by_id("forest_nouns")
			var untouched: LearningTopic = DR.topic_by_id("forest_adjectives")
			var started: LearningTopic = DR.topic_by_id("forest_verbs")
			var single: LearningTopic = DR.topic_by_id("forest_math")
			var locked: LearningTopic = DR.topic_by_id("ocean_nouns")
			var now: int = int(Time.get_unix_time_from_system())
			PD.campaign.level_ratings["forest_nouns"] = Constants.LevelState.COMPLETED
			PD.campaign.level_ratings["forest_adjectives"] = Constants.LevelState.COMPLETED
			PD.campaign.level_ratings["forest_verbs"] = Constants.LevelState.COMPLETED
			_seed(topic, topic.questions[0], 10, 8, now - 9 * 86400)
			_seed(topic, topic.questions[1], 2, 1, now - 8 * 86400)
			for question: LearningQuestion in started.questions:
				_seed(started, question, 5, 4, now)
			_seed(single, single.questions[0], 1, 1, now)
			_seed(locked, locked.questions[0], 1, 1, now - 8 * 86400)
			await story.open_map()
			var before: Dictionary = PD.serialize()
			await story.click(story.map_ui.codex_button)
			var codex: BaseDialog = story.map.dialog_manager.current_dialog
			if not tests.check(codex != null and get_tree().paused, "The map opens the codex through its modal manager"):
				return
			var entry_scroll: ScrollContainer = codex.get_node("%EntryScroll") as ScrollContainer
			tests.check(entry_scroll.is_ancestor_of(codex.get_node("%EnemyPortrait"))
				and entry_scroll.is_ancestor_of(codex.get_node("%EnemyStats"))
				and entry_scroll.is_ancestor_of(codex.get_node("%EnemyName"))
				and entry_scroll.is_ancestor_of(codex.get_node("%EnemyDescription"))
				and entry_scroll.is_ancestor_of(codex.get_node("%Skills"))
				and entry_scroll.find_children("*", "ScrollContainer", true, false).is_empty(),
				"The enemy portrait, stats, description and skills share one scroll without nested text or skill scrolling")
			var tabs: TabContainer = codex.get_node("%Tabs") as TabContainer
			tests.check(tabs.current_tab == 0 and tabs.get_tab_title(0) == "Противники" and tabs.get_tab_title(1) == "Темы",
				"The codex keeps enemies on its first tab and has a separate learning topics tab")
			var panel: StyleBoxFlat = tabs.get_theme_stylebox("panel") as StyleBoxFlat
			tests.check(panel != null and panel.corner_radius_top_left > 0
				and panel.corner_radius_top_left == panel.corner_radius_top_right
				and panel.corner_radius_top_left == panel.corner_radius_bottom_left
				and panel.corner_radius_top_left == panel.corner_radius_bottom_right,
				"Both codex pages share a background with four equally rounded corners")
			await _select_tab(tabs, 1)
			var row: LearningTopicRow = _topic_row(codex, topic.id)
			if tests.check(row != null and row.is_visible_in_tree(), "The topics tab includes the current campaign's learning topic"):
				tests.check(row.title.text == "Лесная тропинка"
					and row.answers.text == "9 из 12 (75%)"
					and row.questions.text == str(topic.questions.size()) and row.status.text == "В процессе"
					and row.status.theme_type_variation == &"CatalogStatusLearning",
					"A topic card shows total questions and one correct-answer cell with the percentage in parentheses")
				var entries: VBoxContainer = codex.get_node("%TopicEntries") as VBoxContainer
				tests.check(is_equal_approx(row.size.x, entries.size.x)
					and row.get_theme_stylebox("panel") is StyleBoxFlat,
					"Each topic is a full-width card using the shared catalog panel style")
				tests.check(row.title.get_global_rect().end.x <= row.questions.global_position.x
					and row.questions.get_global_rect().end.x <= row.answers.global_position.x
					and row.answers.get_global_rect().end.x <= row.status.global_position.x
					and row.get_global_rect().encloses(row.title.get_global_rect())
					and row.get_global_rect().encloses(row.status.get_global_rect())
					and row.get_global_rect().encloses(row.questions.get_global_rect())
					and row.get_global_rect().encloses(row.answers.get_global_rect()),
					"All columns and the status fit inside their card without overlap")
				var badge: StyleBoxFlat = row.status.get_theme_stylebox("normal") as StyleBoxFlat
				tests.check(badge != null and badge.corner_radius_top_left > 0
					and badge.bg_color.r > badge.bg_color.b
					and row.status.size.y < row.size.y and row.status.size.x < 320.0,
					"An in-progress status is a compact rounded yellow badge rather than a full-cell background")
				var questions_heading: Label = codex.get_node("%QuestionsHeading") as Label
				var answers_heading: Label = codex.get_node("%AnswersHeading") as Label
				var status_heading: Label = codex.get_node("%StatusHeading") as Label
				tests.check(answers_heading.text == "Правильных ответов"
					and questions_heading.text == "Вопросов"
					and status_heading.text == "Статус"
					and is_equal_approx(questions_heading.global_position.x, row.questions.global_position.x)
					and is_equal_approx(answers_heading.global_position.x, row.answers.global_position.x)
					and is_equal_approx(status_heading.global_position.x, row.status.global_position.x),
					"The question count, combined correct-answer column and status line up with their headings")
			var empty: LearningTopicRow = _topic_row(codex, untouched.id)
			if tests.check(empty != null, "The codex includes available topics without any independent answers"):
				tests.check(empty.title.text == "Большие и маленькие"
					and empty.answers.text == "—" and empty.answers.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER
					and empty.questions.text == str(untouched.questions.size()) and empty.status.text == "В процессе"
					and empty.status.theme_type_variation == &"CatalogStatusLearning"
					and empty.answers.tooltip_text.is_empty()
					and empty.accessibility_name.contains("нет ответов"),
					"Available topics without answers are in progress with a yellow badge and a centered dash")
				if row != null:
					tests.check(is_equal_approx(row.size.x, empty.size.x)
						and is_equal_approx(row.answers.global_position.x, empty.answers.global_position.x),
						"Card widths and numeric columns remain aligned across topics with different titles and history")
			var reinforced: LearningTopicRow = _topic_row(codex, started.id)
			if tests.check(reinforced != null, "The codex includes a topic with repeated checks of every question"):
				tests.check(reinforced.status.text == "Выучено" and reinforced.status.theme_type_variation == &"CatalogStatusLearned"
					and reinforced.questions.text == str(started.questions.size())
					and reinforced.answers.text == "%d из %d (80%%)" % [4 * started.questions.size(), 5 * started.questions.size()],
					"A reinforced topic shows correct answers out of all attempts with the percentage in the same cell")
			var one_answer: LearningTopicRow = _topic_row(codex, single.id)
			if tests.check(one_answer != null, "The codex includes a topic with just one correct answer"):
				tests.check(one_answer.answers.text == "1 из 1 (100%)"
					and one_answer.questions.text == str(single.questions.size()) and one_answer.status.text == "В процессе",
					"One correct answer does not claim a whole topic is well reinforced")
			var hidden: LearningTopicRow = _topic_row(codex, locked.id)
			if tests.check(hidden != null, "The codex reserves a concealed entry for a locked campaign topic"):
				tests.check(hidden.title.text == "???" and not hidden.answers.visible
					and hidden.status.visible and not hidden.questions.visible
					and hidden.answers.text.is_empty()
					and hidden.status.text == "Закрыта" and hidden.questions.text.is_empty()
					and hidden.status.theme_type_variation == &"CatalogStatusLocked"
					and hidden.answers.tooltip_text.is_empty() and hidden.accessibility_name == "???, Закрыта",
					"A locked topic shows question marks and its closed status without leaking statistics")
				if row != null:
					tests.check(is_equal_approx(hidden.status.global_position.x, row.status.global_position.x),
						"The closed status stays in the same last column when numeric cells are hidden")
			var island_topic: LearningTopicRow = _topic_row(codex, "forest_quiz")
			tests.check(island_topic != null and island_topic.title.text == "Секреты леса"
				and island_topic.status.text != "Закрыта" and island_topic.questions.visible
				and island_topic.questions.text == str(DR.topic_by_id("forest_quiz").questions.size()),
				"The island's vocabulary is visible before clearing its patrols")
			tests.check(_topic_row(codex, "english_basics") == null and _topic_row(codex, "forest_nouns_master") == null
				and _topic_row(codex, "forest_review") == null,
				"The codex includes only assigned level topics, not library variants or a separate boss topic")
			var scroll: ScrollContainer = codex.get_node("%TopicsScroll") as ScrollContainer
			tests.check(scroll.get_v_scroll_bar().max_value > scroll.size.y, "The full topics catalog remains vertically scrollable")
			story.capture("learning-codex-topics")
			await _select_tab(tabs, 0)
			tests.check((codex.get_node("%EnemyName") as Label).text == "???", "Switching tabs preserves enemy discovery concealment")
			story.capture("learning-codex-enemies")
			await story.click(codex.get_node("%CloseButton") as Button)
			tests.check(not story.map.dialog_manager.is_open and not get_tree().paused and PD.serialize() == before,
				"Browsing both codex tabs changes no learning or campaign state and returns control to the map")
		)

		await tests.it("repeats the current island material in its boss battle", func() -> void:
			story.prepare_single_wave("forest_boss", [StoryBattle.enemy(5)])
			var forest: ZoneData = DR.zone_by_id("forest")
			for level: CampaignLevelData in forest.levels:
				if not level.is_boss:
					PD.campaign.level_ratings[level.id] = Constants.LevelState.COMPLETED
			story.refresh_player()
			await story.open_map()
			await story.select_level("forest_boss")
			tests.check(_card_topic() == forest.levels.back().opponent(forest.levels.size() - 1).display_name
				and story.map_ui.level_card.loot.essence.is_visible_in_tree() and not story.map_ui.level_card.loot.essence_count.visible,
				"The encounter identifies the boss and its loot")
			_check_card_layout()
			story.capture("learning-boss-card")
			await story.play_selected()
			var expected: Dictionary[LearningQuestion, LearningTopic] = {}
			for level: CampaignLevelData in forest.levels:
				if level.is_boss or Constants.LearningTag.MATH in level.topic.tags:
					continue
				for question: LearningQuestion in level.topic.questions:
					expected[question] = level.topic
			tests.check(story.battle.level_data.topic == null and story.battle.question_pool == expected,
				"The boss reviews the island vocabulary with its source topics and excludes arithmetic")
			await _pause_action("RestartButton")
			await story.battle_idle()
			tests.check(story.battle.question_pool == expected, "Restarting an unfinished boss preserves its question pool")
			story.capture("learning-boss-question")
			var source: LearningTopic = story.battle.question_topic()
			var question: LearningQuestion = story.battle.question
			tests.check(expected.get(question) == source and source.questions.has(question),
				"The displayed boss question belongs to its ordinary source lesson in this zone")
			for option: String in story.battle.options:
				tests.check(source.questions.any(func(candidate: LearningQuestion) -> bool: return candidate.correct_answer == option),
					"Boss answer options come from the question's own full source topic")
			await story.answer()
			tests.check(story.battle.state == Constants.BattleState.VICTORY and story.battle.waves_completed == 1
				and PD.campaign.is_zone_completed(forest) and PD.campaign.level_ratings["forest_boss"] == Constants.LevelState.GOLD,
				"A correct answer from the mixed zone pool completes the prepared wave and earns the boss trophy")
			tests.check(not PD.player.topic_last_practiced_at.has("forest_review")
				and PD.player.topic_last_practiced_at.size() == 1 and PD.player.topic_last_practiced_at.has(source.id)
				and PD.player.question_progress[question.id].correct_count == 1,
				"The boss answer updates its actual source topic and question rather than creating a separate boss history")
			tests.check(not story.result_dialog().retry_button.visible and not PD.select_level("forest_boss"),
				"The completed boss cannot be restarted or selected again")
		)

		await tests.it("replays a learned lesson using its own topic", func() -> void:
			var forest: ZoneData = DR.zone_by_id("forest")
			var robots: ZoneData = DR.zone_by_id("robots")
			for level: CampaignLevelData in forest.levels:
				PD.campaign.level_ratings[level.id] = Constants.LevelState.GOLD
			PD.campaign.visited_zone_ids = [forest.id, robots.id]
			PD.campaign.last_level_id = "robots_nouns"
			for level: CampaignLevelData in robots.levels:
				if level.topic != null:
					for question: LearningQuestion in level.topic.questions:
						_seed(level.topic, question, 5, 4, 100)
			story.refresh_player()
			var saved: Dictionary = PD.serialize()
			PD.restore(saved)
			tests.check(PD.serialize() == saved, "Loading learned material adds no next-topic or scheduling fields to the save")
			await story.open_map()
			await story.select_level("robots_nouns")
			var assigned: LearningTopic = DR.level_by_id("robots_nouns").topic
			tests.check(_card_topic() == assigned.title
				and story.map_ui.level_card.learning_summary.text == assigned.description,
				"Even when all local topics are learned, the card keeps the selected level's own topic")
			story.capture("learning-fixed-topic-replay")
			await story.play_selected()
			for index: int in 6:
				tests.check(story.battle.question_topic() == assigned and assigned.questions.has(story.battle.question),
					"A learned ordinary level keeps every question in its assigned topic, including the fifth")
				await story.answer()
		)

	)
	await tests.describe("Question controls", func() -> void:
		await tests.it("accepts a word problem with numeric answers above twenty", func() -> void:
			var level_id: String = "lab_math"
			var prompt: String = "В девяти наборах по 7 карточек безопасности. Сколько карточек всего?"
			var product: String = "63"
			for previous: CampaignLevelData in DR.data.campaign.all_levels():
				if previous.id == level_id:
					break
				PD.campaign.level_ratings[previous.id] = Constants.LevelState.COMPLETED
			var topic: LearningTopic = PD.campaign.learning_topic(DR.level_by_id(level_id))
			story.prepare_single_wave(level_id, [StoryBattle.enemy(5 * topic.questions.size())])
			story.refresh_player()
			await story.open_map()
			await story.select_level(level_id)
			tests.check(_card_topic() == topic.title
				and story.map_ui.level_card.learning_summary.text == topic.description
				and _card_tags() == PackedStringArray(["Математика", "Счёт"]),
				"The real map card explains the island's multiplication topic and retains its math badges")
			await story.play_selected()
			await _find_prompt(prompt)
			var question: LearningQuestion = story.battle.question
			tests.check(story.battle.question_topic() == topic and question.text == prompt
				and question.correct_answer == product and story.battle_ui.prompt_label.text == prompt
				and story.battle_ui.answers.buttons[story.battle.correct_slot].text == product,
				"The real word problem and numeric answer match the independently calculated product")
			var answers: BattleAnswers = story.battle_ui.answers
			var distinct: Dictionary[String, bool] = {}
			for button: Button in answers.buttons:
				distinct[button.text] = true
				tests.check(button.text.is_valid_int() and answers.get_global_rect().encloses(button.get_global_rect()),
					"Numeric options above twenty fit the actual answer controls")
			tests.check(distinct.size() == 3, "The word problem offers three different numeric options")
			story.capture("word-problem-numeric-answers")
			await _finish_lesson()
			tests.check(story.battle.state == Constants.BattleState.VICTORY,
				"The displayed correct numeric answer is accepted through its real control")
		)

		await tests.it("shows a Russian phrase with English answer choices", func() -> void:
			var level_id: String = "lab_gaps"
			var question_id: String = "en.word_clean_goggles_gaps"
			var prompt: String = "чистые защитные очки"
			for previous: CampaignLevelData in DR.data.campaign.all_levels():
				if previous.id == level_id:
					break
				PD.campaign.level_ratings[previous.id] = Constants.LevelState.COMPLETED
			story.prepare_single_wave(level_id, [StoryBattle.enemy(5 * PD.campaign.learning_topic(DR.level_by_id(level_id)).questions.size())])
			story.refresh_player()
			await story.open_map()
			await story.select_level(level_id)
			tests.check(story.map_ui.level_card.learning_summary.text
				== "Описывай лабораторные вещи короткими английскими сочетаниями.",
				"The map explains the phrase translation task")
			await story.play_selected()
			await _find_prompt(prompt)
			tests.check(story.battle.question.id == question_id and story.battle_ui.prompt_label.text == prompt
				and story.battle.question_topic().instruction == "Переведи сочетание на английский",
				"The battle asks for an English phrase")
			tests.check(story.battle.question.correct_answer == "clean goggles"
				and story.battle_ui.answers.buttons[story.battle.correct_slot].text == "clean goggles",
				"The button shows the complete English phrase")
			story.capture("russian-context-english-answers")
			await _finish_lesson()
			tests.check(story.battle.state == Constants.BattleState.VICTORY
				and PD.player.question_progress[question_id].correct_count == 1,
				"The English answer is accepted through the real control and history uses the stable question ID")
		)

		await tests.it("shows a Russian quiz prompt with English answer choices", func() -> void:
			var level_id: String = "lab_quiz"
			var question_id: String = "en.word_teacher_quiz"
			var prompt: String = "В лаборатории пролилась неизвестная жидкость. Отойди подальше. Кому сообщить?"
			var answer: String = "teacher"
			for previous: CampaignLevelData in DR.data.campaign.all_levels():
				if previous.id == level_id:
					break
				PD.campaign.level_ratings[previous.id] = Constants.LevelState.COMPLETED
			story.prepare_single_wave(level_id, [StoryBattle.enemy(5 * PD.campaign.learning_topic(DR.level_by_id(level_id)).questions.size())])
			story.refresh_player()
			await story.open_map()
			await story.select_level(level_id)
			tests.check(story.map_ui.level_card.learning_summary.text.begins_with("Отвечай по-английски"),
				"The quiz card explicitly describes English answer options")
			await story.play_selected()
			await _find_prompt(prompt)
			tests.check(story.battle_ui.prompt_label.get_line_count() > 1
				and story.battle_ui.prompt_label.get_visible_line_count() == story.battle_ui.prompt_label.get_line_count(),
				"The longer Russian context wraps without hiding any lines")
			tests.check(story.battle.question.id == question_id and story.battle_ui.prompt_label.text == prompt
				and story.battle.question.correct_answer == answer,
				"The safety quiz keeps its Russian question and stable ID with the correct English answer")
			var russian_letters: RegEx = RegEx.create_from_string("[А-Яа-яЁё]")
			for button: Button in story.battle_ui.answers.buttons:
				tests.check(russian_letters.search(button.text) == null
					and story.battle_ui.answers.get_global_rect().encloses(button.get_global_rect()),
					"Every displayed quiz option is English and stays within the answer controls")
			tests.check(story.battle_ui.answers.buttons[story.battle.correct_slot].text == answer,
				"The concise English safety answer appears on the real correct-answer control")
			story.capture("russian-quiz-english-answers")
			await _finish_lesson()
			tests.check(story.battle.state == Constants.BattleState.VICTORY
				and PD.player.question_progress[question_id].correct_count == 1,
				"The English quiz answer is accepted and records history under the original ID")
		)

	)
	await tests.finish()


func _find_prompt(prompt: String) -> void:
	for index: int in story.battle.question_pool.size():
		if story.battle.question.text == prompt:
			return
		await story.answer()
	tests.check(false, "Missing prompt in the shuffled lesson: " + prompt)


func _finish_lesson() -> void:
	for index: int in story.battle.question_pool.size() - story.battle.turns:
		await story.answer()


func _check_card_layout() -> void:
	var card: MapLevelCard = story.map_ui.level_card
	var bounds: Rect2 = card.get_global_rect()
	var topic_title: Label = card.learning_title if card.learning_title.visible else card.level_title
	tests.check(bounds.encloses(topic_title.get_global_rect())
		and bounds.encloses(card.learning_summary.get_global_rect())
		and bounds.encloses(card.topic_tags.get_global_rect())
		and bounds.encloses(card.play_button.get_global_rect()),
		"The topic title, badges, description and Play button stay inside the card")
	var fills: Array[Color] = []
	var outlines: Array[Color] = []
	for child: Node in card.topic_tags.get_children():
		var tag: TopicTag = child as TopicTag
		tests.check(card.topic_tags.get_global_rect().encloses(tag.get_global_rect()),
			"Topic badges flow within the available card width")
		var style: StyleBoxFlat = tag.get_theme_stylebox("normal") as StyleBoxFlat
		if tests.check(style != null and style.border_width_left == 2 and style.border_width_top == 2
			and style.border_width_right == 2 and style.border_width_bottom == 2
			and style.corner_radius_top_left >= 20 and style.content_margin_left >= 16
			and style.bg_color.a == 1.0 and style.border_color.a == 1.0,
			"Each topic tag has a filled rounded badge with a visible outline and text padding"):
			tests.check(not fills.has(style.bg_color) and not outlines.has(style.border_color)
				and tag.get_theme_color("font_color").get_luminance() < 0.4,
				"Different tags have different fill and outline colors with dark readable text")
			fills.append(style.bg_color)
			outlines.append(style.border_color)


func _select_tab(tabs: TabContainer, index: int) -> void:
	var bar: TabBar = tabs.get_tab_bar()
	await story.click_at(bar.get_global_transform_with_canvas() * bar.get_tab_rect(index).get_center())
	tests.check(tabs.current_tab == index, "A real tab click selects the requested codex page")


func _topic_row(codex: BaseDialog, topic_id: String) -> LearningTopicRow:
	var entries: VBoxContainer = codex.get_node("%TopicEntries") as VBoxContainer
	for child: Node in entries.get_children():
		var row: LearningTopicRow = child as LearningTopicRow
		if row.topic_id == topic_id:
			return row
	return null


func _pause_action(button_name: String) -> void:
	await story.click(story.battle_ui.menu_button)
	var pause: BaseDialog = story.battle.dialog_manager.current_dialog
	if tests.check(pause != null and get_tree().paused, "The actual pause menu opens"):
		await story.click(pause.get_node("%" + button_name) as Button)


func _card_topic() -> String:
	var card: MapLevelCard = story.map_ui.level_card
	return card.learning_title.text if card.learning_title.visible else card.level_title.text


func _card_tags() -> PackedStringArray:
	var result: PackedStringArray = []
	for child: Node in story.map_ui.level_card.topic_tags.get_children():
		var tag: TopicTag = child as TopicTag
		result.append(tag.text)
	return result


func _seed(topic: LearningTopic, question: LearningQuestion, shown: int, correct: int, checked_at: int) -> void:
	var history: QuestionProgress = QuestionProgress.new()
	history.restore({"shown_count": shown, "correct_count": correct, "last_checked_at": checked_at})
	PD.player.question_progress[question.id] = history
	PD.player.topic_last_practiced_at[topic.id] = checked_at
