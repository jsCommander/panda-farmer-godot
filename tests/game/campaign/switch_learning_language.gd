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
	var restore_path: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--restore-language-fixture="):
			restore_path = argument.trim_prefix("--restore-language-fixture=")
	if not restore_path.is_empty():
		await tests.describe("Language persistence", func() -> void:
			await tests.it("restores the selected course and the other panda in a fresh process", func() -> void:
				var path: String = restore_path
				var allowed: String = ProjectSettings.globalize_path("res://temp/ui-review/save-fixtures/")
				if not tests.check(path.begins_with(allowed) and path.get_file().begins_with("story_")
					and path.simplify_path() == path, "Child process reads only an explicitly isolated language fixture"):
					return
				PD.restore(SD.read_progress_file(path))
				tests.check(PD.learning_language == "ka" and not PD.player.question_progress.is_empty(),
					"A fresh process restores the chosen language and its completed learning history")
				await story.open_map()
				await _choose_language("en")
				tests.check(PD.player.money == 275 and PD.player.equipment_slot("hand").item_id == "rootbreaker"
					and PD.player.question_progress["apple"].shown_count == 5
					and PD.campaign.last_level_id == "forest_adjectives",
					"The other language's wallet, weapon, location and learning history also survive a process restart")
			)
		)
		await tests.finish()
		return
	await tests.describe("Learning language", func() -> void:
		await tests.it("opens language choices separately and returns without changing progress", func() -> void:
			await story.open_map()
			var before: Dictionary = PD.serialize()
			var dialog: LearningLanguageDialog = await _open_language(true)
			if dialog == null:
				return
			await story.click(dialog.back_button)
			if not await story.until(func() -> bool: return story.map.dialog_manager.current_dialog is PauseDialog,
				"Back returns to settings rather than closing them"):
				return
			tests.check(PD.serialize() == before and get_tree().paused,
				"Browsing available languages and returning keeps the current panda and settings pause")
			var pause: PauseDialog = story.map.dialog_manager.current_dialog as PauseDialog
			await story.click(pause.language_button)
			for pressed: bool in [true, false]:
				var escape: InputEventKey = InputEventKey.new()
				escape.keycode = KEY_ESCAPE
				escape.pressed = pressed
				get_viewport().push_input(escape, true)
			if not await story.until(func() -> bool: return story.map.dialog_manager.current_dialog is PauseDialog,
				"Escape also returns from language choices to settings"):
				return
			pause = story.map.dialog_manager.current_dialog as PauseDialog
			await story.click(pause.language_button)
			dialog = story.map.dialog_manager.current_dialog as LearningLanguageDialog
			await story.click(dialog.buttons[PD.learning_language])
			if not await story.until(func() -> bool: return story.map.dialog_manager.current_dialog is PauseDialog,
				"Choosing the current language returns without creating another progression"):
				return
			pause = story.map.dialog_manager.current_dialog as PauseDialog
			await story.click(pause.resume_button)
			tests.check(PD.serialize() == before and not get_tree().paused and not story.map.dialog_manager.is_open,
				"Continuing leaves settings without changing language or progress")
		)

		await tests.it("switches courses without losing either panda or learning history", func() -> void:
			PD.player.money = 275
			PD.campaign.level_ratings["forest_nouns"] = Constants.LevelState.GOLD
			PD.campaign.owned_item_ids.append("rootbreaker")
			PD.player.equipment_slot("hand").item_id = "rootbreaker"
			PD.campaign.last_level_id = "forest_adjectives"
			var history: QuestionProgress = QuestionProgress.new()
			history.restore({"shown_count": 5, "correct_count": 3, "last_checked_at": 123})
			PD.player.question_progress["apple"] = history
			PD.player.topic_last_practiced_at["forest_nouns"] = 123
			story.refresh_player()
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(1)])
			var path: String = story.save_fixture()
			await story.open_map()
			var english: Dictionary = {"player": PD.player.serialize(), "campaign": PD.campaign.serialize()}
			await _choose_language("ka", true)
			tests.check(PD.learning_language == "ka" and PD.player.question_progress.is_empty()
				and PD.player.money == GamePlayerState.player_template().money and PD.player.equipment_slot("hand").item_id.is_empty()
				and PD.campaign.level_state("forest_nouns") == Constants.LevelState.UNLOCKED,
				"Choosing Georgian loads a fresh panda and learning history instead of borrowing the English progression")
			tests.check(is_same(PD.campaign.zones[0], DR.campaign_template().zones[0])
				and PD.campaign.learning_topic(DR.level_by_id("forest_nouns")).tags.has(Constants.LearningTag.GEORGIAN),
				"The new course uses the same authored island with its Georgian learning topic")
			await story.play_level("forest_nouns")
			tests.check(story.battle.question_topic().tags.has(Constants.LearningTag.GEORGIAN)
				and story.battle.question.correct_answer == story.battle.options[story.battle.correct_slot],
				"The real battle uses the selected course's questions and answer options")
			for button: Button in story.battle_ui.answers.buttons:
				var font: Font = button.get_theme_font("font")
				tests.check(font == PD.campaign.learning_course.answer_font
					and font.has_char("ა".unicode_at(0)) and font.has_char("ჰ".unicode_at(0)),
					"Georgian answer controls use the selected course's font with Georgian glyphs")
			var practiced_topic_id: String = story.battle.question_topic().id
			await story.capture("georgian-battle")
			await story.click(story.battle.menu_button)
			var pause: PauseDialog = story.battle.dialog_manager.current_dialog as PauseDialog
			tests.check(not pause.language_button.is_visible_in_tree(),
				"Combat does not offer a language change that would interrupt the current attempt")
			var before_rejection: Dictionary = PD.serialize()
			var rejections: Array[String] = []
			var on_rejected: Callable = func(error: String) -> void: rejections.append(error)
			SB.learning_language_completed.connect(on_rejected)
			SB.learning_language_requested.emit("en")
			SB.learning_language_completed.disconnect(on_rejected)
			tests.check(PD.serialize() == before_rejection and rejections.size() == 1 and not rejections[0].is_empty(),
				"The profile owner also rejects a course-change request during an unfinished battle")
			await story.click(pause.resume_button)
			await story.battle_idle()
			await story.answer()
			tests.check(story.battle.is_finished() and not PD.player.question_progress.is_empty(),
				"Finishing a real Georgian lesson records its own answers")
			await story.return_to_map()
			await story.click(story.map_ui.codex_button)
			var codex: BaseDialog = story.map.dialog_manager.current_dialog
			var tabs: TabContainer = codex.get_node("%Tabs") as TabContainer
			var tab_bar: TabBar = tabs.get_tab_bar()
			await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
			var practiced_row: LearningTopicRow
			var english_row_visible: bool = false
			for child: Node in (codex.get_node("%TopicEntries") as VBoxContainer).get_children():
				var row: LearningTopicRow = child as LearningTopicRow
				if row.topic_id == practiced_topic_id:
					practiced_row = row
				english_row_visible = english_row_visible or row.topic_id == "forest_nouns"
			tests.check(practiced_row != null and practiced_row.answers.text == "1 из 1 (100%)" and not english_row_visible,
				"The codex shows the Georgian lesson and its answer history, not the English version of the same lesson")
			await story.capture("georgian-codex")
			await story.click(codex.get_node("%CloseButton") as Button)
			var georgian: Dictionary = {"player": PD.player.serialize(), "campaign": PD.campaign.serialize()}
			await _choose_language("en")
			tests.check(PD.player.serialize() == english.player and PD.campaign.serialize() == english.campaign,
				"Returning to English restores the exact original panda, purchases, results and answer history")
			await _choose_language("ka")
			tests.check(PD.player.serialize() == georgian.player and PD.campaign.serialize() == georgian.campaign,
				"Returning to Georgian resumes its completed lesson rather than starting again")
			var saved: Dictionary = SD.read_progress_file(path)
			tests.check(saved.learning_language == "ka" and saved.language_profiles.en == JSON.parse_string(JSON.stringify(english))
				and saved.player == JSON.parse_string(JSON.stringify(georgian.player))
				and saved.campaign == JSON.parse_string(JSON.stringify(georgian.campaign)),
				"One saved file retains the chosen language and both independent progress slots")
			SD.enabled = false
			var output: Array[String] = []
			var exit_code: int = OS.execute(OS.get_executable_path(), PackedStringArray([
				"--headless", "--path", ProjectSettings.globalize_path("res://"),
				"res://tests/game/campaign/switch_learning_language.tscn", "--", "--test-profile",
				"--restore-language-fixture=" + path]), output, true)
			for line: String in output:
				print(line)
			tests.check(exit_code == 0 and str(output).contains("PASS switch_learning_language"),
				"A fresh process can resume either language from the same file")
		)

		await tests.it("unlocks the next Georgian island after its first boss", func() -> void:
			var prepared: Dictionary = PD.serialize()
			prepared.learning_language = "ka"
			for level: CampaignLevelData in DR.campaign_template().zones[0].levels:
				if not level.is_boss:
					prepared.campaign.level_ratings[level.id] = Constants.LevelState.COMPLETED
			prepared.campaign.last_level_id = "forest_boss"
			PD.restore(prepared)
			story.prepare_single_wave("forest_boss", [StoryBattle.enemy(1)])
			await story.open_map()
			await story.play_level("forest_boss")
			var includes_foreign_material: bool = false
			for topic: LearningTopic in story.battle.question_pool.values():
				includes_foreign_material = includes_foreign_material or not topic.tags.has(Constants.LearningTag.GEORGIAN)
			tests.check(not includes_foreign_material and story.battle.question_pool.size() > story.battle.question_topic().questions.size(),
				"The boss reviews multiple Georgian topics without English words or arithmetic")
			await story.answer()
			await story.return_to_map()
			tests.check(PD.campaign.level_state("forest_boss") == Constants.LevelState.GOLD
				and PD.campaign.is_zone_unlocked(1) and PD.campaign.pending_zone_reveal_ids.is_empty(),
				"Beating the first Georgian boss keeps its trophy and reveals the next island normally")
			await story.play_level("robots_nouns")
			tests.check(story.battle.question_topic().tags.has(Constants.LearningTag.GEORGIAN)
				and story.battle.question_topic().id != DR.level_by_id("robots_nouns").topic.id,
				"The newly revealed island starts its own Georgian lesson, not English source content")
			await story.capture("georgian-second-island")
		)

		await tests.it("practices familiar Georgian words where the English course teaches arithmetic", func() -> void:
			var prepared: Dictionary = PD.serialize()
			for id: String in ["forest_nouns", "forest_adjectives", "forest_verbs"]:
				prepared.campaign.level_ratings[id] = Constants.LevelState.COMPLETED
			prepared.campaign.last_level_id = "forest_math"
			prepared.language_profiles["en"] = {"player": prepared.player.duplicate(true),
				"campaign": prepared.campaign.duplicate(true)}
			prepared.learning_language = "ka"
			PD.restore(prepared)
			story.save_fixture()
			story.prepare_single_wave("forest_math", [StoryBattle.enemy(1)])
			await story.open_map()
			await story.select_level("forest_quiz")
			var lesson: CampaignLevelData = DR.level_by_id("forest_math")
			var practice: LearningTopic = PD.campaign.learning_topic(lesson)
			tests.check(story.map_ui.level_card.unlock_alert.message.contains(practice.title),
				"The locked next lesson names its Georgian word-practice prerequisite, not a math lesson")
			await story.click(story.map_ui.level_card.close_button)
			await story.select_level("forest_math")
			tests.check(story.map_ui.level_card.level_title.text == practice.title
				and story.map_ui.level_card.learning_summary.text == practice.description
				and story.map_ui.level_card.play_button.is_visible_in_tree()
				and story.marker(lesson.id).accessibility_name == practice.title,
				"The same map encounter presents Georgian language practice with its own title and description")
			await story.capture("georgian-word-practice-card")
			await story.play_selected()
			var question_id: String = story.battle.question.id
			tests.check(story.battle.question_topic() == practice
				and story.battle_ui.prompt_label.text == story.battle.question.text
				and story.battle_ui.answers.buttons[story.battle.correct_slot].text == story.battle.question.correct_answer
				and story.battle.question.correct_answer.split(" ", false).size() == 1,
				"The first island repeats one Georgian word at a time rather than introducing a phrase or number")
			await story.capture("georgian-word-practice-battle")
			await story.answer()
			tests.check(PD.player.question_progress[question_id].correct_count == 1
				and PD.player.topic_last_practiced_at.has(practice.id)
				and PD.campaign.level_state(lesson.id) == Constants.LevelState.GOLD
				and PD.campaign.is_level_unlocked("forest_quiz")
				and PD.campaign.is_content_unlocked(lesson.reward),
				"The word answer records Georgian practice, earns the existing trophy reward and opens the next lesson")
			await story.return_to_map()
			await _choose_language("en")
			tests.check(PD.campaign.learning_topic(lesson) == lesson.topic
				and PD.campaign.learning_topic(lesson).tags.has(Constants.LearningTag.MATH)
				and not PD.player.question_progress.has(question_id),
				"English retains its original arithmetic lesson and never inherits Georgian word history")
			await story.select_level(lesson.id)
			tests.check(story.map_ui.level_card.level_title.text == lesson.display_name
				and story.map_ui.level_card.learning_summary.text == lesson.topic.description,
				"English keeps the original title and arithmetic instructions for the same map encounter")
			await story.play_selected()
			tests.check(story.battle.question_topic() == lesson.topic
				and story.battle.question.correct_answer.is_valid_int(),
				"Starting the English lesson still presents its numeric answer")
			await story.capture("english-arithmetic-battle")
		)

		await tests.it("plays the final island in Georgian and records its learning history", func() -> void:
			var prepared: Dictionary = PD.serialize()
			prepared.learning_language = "ka"
			for level: CampaignLevelData in DR.campaign_template().all_levels():
				if level.id != "computer_quiz":
					prepared.campaign.level_ratings[level.id] = Constants.LevelState.COMPLETED
			prepared.campaign.last_level_id = "computer_quiz"
			PD.restore(prepared)
			story.prepare_single_wave("computer_quiz", [StoryBattle.enemy(1)])
			await story.open_map()
			await story.play_level("computer_quiz")
			var topic_id: String = story.battle.question_topic().id
			var question_id: String = story.battle.question.id
			tests.check(story.battle.question_topic().tags.has(Constants.LearningTag.GEORGIAN)
				and story.battle_ui.prompt_label.text == story.battle.question.text
				and story.battle_ui.answers.buttons[story.battle.correct_slot].text == story.battle.question.correct_answer,
				"The final island presents a Russian question with playable Georgian answers")
			await story.capture("georgian-final-island")
			await story.answer()
			tests.check(PD.player.question_progress[question_id].correct_count == 1
				and PD.player.topic_last_practiced_at.has(topic_id)
				and PD.campaign.level_state("computer_quiz") == Constants.LevelState.GOLD,
				"A correct final-island answer records Georgian practice and the normal level trophy")
		)

		if OS.get_cmdline_user_args().has("--failure-paths"):
			await tests.it("keeps the current course when saving the switch fails", func() -> void:
				var path: String = story.save_fixture()
				await story.open_map()
				var before: Dictionary = PD.serialize()
				var saved: String = FileAccess.get_file_as_string(path)
				var dialog: LearningLanguageDialog = await _open_language()
				if dialog == null:
					return
				SD.save_path = path + ".missing/progress.json"
				await story.click(dialog.buttons["ka"])
				SD.save_path = path
				tests.check(PD.serialize() == before and FileAccess.get_file_as_string(path) == saved
					and dialog.feedback.kind == UIAlert.Kind.ERROR
					and dialog.buttons["en"].button_pressed and get_tree().paused,
					"A write failure keeps the original slot, selected button and file intact and explains the failure")
				await story.capture("language-switch-save-failed")
				await story.click(dialog.back_button)
				if not await story.until(func() -> bool: return story.map.dialog_manager.current_dialog is PauseDialog,
					"The failed switch can return to settings"):
					return
				var pause: PauseDialog = story.map.dialog_manager.current_dialog as PauseDialog
				await story.click(pause.resume_button)
				tests.check(not get_tree().paused and not story.map.dialog_manager.is_open,
					"The player can leave the error and continue the original course")
			)
	)
	await tests.finish()


func _choose_language(language_id: String, capture_menu: bool = false) -> void:
	var previous_id: int = story.map.get_instance_id()
	var dialog: LearningLanguageDialog = await _open_language(capture_menu)
	if dialog == null:
		return
	await story.click(dialog.buttons[language_id])
	if not await story.until(func() -> bool:
		return get_tree().current_scene is WorldMap and get_tree().current_scene.get_instance_id() != previous_id,
		"Choosing another course reloads the map for its own progress"):
		return
	story.map = get_tree().current_scene as WorldMap
	story.map_ui = story.map.map_ui
	story.map_canvas = story.map.map_canvas
	await story.frames()
	tests.check(not story.map.dialog_manager.is_open and not get_tree().paused,
		"Switching courses releases the modal pause and returns control to the map")


func _open_language(capture_menu: bool = false) -> LearningLanguageDialog:
	await story.click(story.map.menu_button)
	var pause: PauseDialog = story.map.dialog_manager.current_dialog as PauseDialog
	if not tests.check(pause != null, "The map settings open through the normal menu control"):
		return null
	var bounds: Rect2 = get_viewport().get_visible_rect()
	tests.check(bounds.encloses(pause.exit_button.get_global_rect())
		and bounds.encloses(pause.language_button.get_global_rect())
		and pause.language_button.get_global_rect().end.y < pause.saves_button.get_global_rect().position.y,
		"The settings keep a reachable language entry before import and export")
	if capture_menu:
		await story.capture("learning-language-settings")
	await story.click(pause.language_button)
	var dialog: LearningLanguageDialog = story.map.dialog_manager.current_dialog as LearningLanguageDialog
	if not tests.check(dialog != null and get_tree().paused, "The language entry opens its own paused selection menu"):
		return null
	tests.check(dialog.buttons[PD.learning_language].button_pressed
		and bounds.encloses(dialog.back_button.get_global_rect()),
		"The selection menu marks the current language and keeps Back reachable")
	for option: LearningLanguageOption in dialog.buttons.values():
		tests.check(bounds.encloses(option.get_global_rect()) and not option.title.text.is_empty()
			and option.get_global_rect().encloses(option.title.get_global_rect())
			and option.selected_mark.is_visible_in_tree() == option.button_pressed,
			"Each language offers a readable name and an unambiguous current selection")
	if capture_menu:
		await story.capture("learning-language-choices")
	return dialog
