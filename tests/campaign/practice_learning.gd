extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	var fixture_path: String = ""
	var question_id: String = ""
	var topic_id: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--restore-learning-fixture="):
			fixture_path = argument.trim_prefix("--restore-learning-fixture=")
		elif argument.begins_with("--question-id="):
			question_id = argument.trim_prefix("--question-id=")
		elif argument.begins_with("--topic-id="):
			topic_id = argument.trim_prefix("--topic-id=")
	if not fixture_path.is_empty():
		await _check_fresh_process(fixture_path, topic_id, question_id)
		await story.finish()
		return
	if OS.get_cmdline_user_args().has("--progressive-math-only"):
		await _check_progressive_math_lessons()
		await story.finish()
		return
	if OS.get_cmdline_user_args().has("--codex-only"):
		await story.reset_case("codex_topics")
		await _check_codex_topics()
		await story.finish()
		return
	if OS.get_cmdline_user_args().has("--topic-cards-only"):
		await story.reset_case("topic_feedback")
		await _check_topic_feedback()
		await story.reset_case("ocean_topic_card")
		await _check_ocean_card()
		await story.reset_case("adjective_topic_card")
		await _check_adjective_card()
		await story.reset_case("math_topic_card")
		await _check_math_card()
		await story.finish()
		return
	_check_learning_content()
	await story.reset_case("answers_saved_after_defeat")
	await _check_answer_and_correction()
	SD.enabled = false
	SD.save_path = SD.SAVE_PATH
	await story.reset_case("answers_saved_after_victory")
	await _check_victory_progress()
	await story.reset_case("unfinished_battle_exit")
	await _check_unfinished_exit()
	await story.reset_case("topic_feedback")
	await _check_topic_feedback()
	await story.reset_case("ocean_topic_card")
	await _check_ocean_card()
	await story.reset_case("adjective_topic_card")
	await _check_adjective_card()
	await story.reset_case("math_topic_card")
	await _check_math_card()
	await story.reset_case("codex_topics")
	await _check_codex_topics()
	await story.reset_case("boss_repeats_its_zone")
	await _check_boss_pool()
	await story.reset_case("learned_level_keeps_its_topic")
	await _check_level_replay()
	await story.reset_case("space_introduces_multiplication")
	await _check_late_math_lesson("space_math")
	await story.reset_case("necropolis_keeps_multiplication_light")
	await _check_late_math_lesson("necropolis_math")
	await _check_progressive_math_lessons()
	await story.finish()


func _check_learning_content() -> void:
	var content: Dictionary[String, LearningQuestion] = {}
	var consistent_ids: bool = true
	for topic: LearningTopic in DR.learning_topics.values():
		story.check(topic.questions.size() == 16, "Authored topic %s contains exactly sixteen questions" % topic.id)
		for question: LearningQuestion in topic.questions:
			if content.has(question.id):
				var previous: LearningQuestion = content[question.id]
				consistent_ids = consistent_ids and question.text == previous.text \
					and question.correct_answer == previous.correct_answer
			content[question.id] = question
	story.check(consistent_ids, "Shared permanent question IDs always refer to the same prompt and correct answer")
	var expected_zones: Array[String] = ["forest", "robots", "ocean", "space", "necropolis"]
	for index: int in expected_zones.size():
		var zone: ZoneData = DR.campaign.zones[index]
		var math: LearningTopic = DR.level_by_id(zone.id + "_math").topic
		story.check(zone.id == expected_zones[index] and math.id == zone.id + "_math",
			"The authored campaign keeps arithmetic in its intended zone order")
		var multiplication_count: int = 0
		var math_levels: int = 0
		for level: CampaignLevelData in zone.levels:
			if level.topic != null and level.topic.tags.has(Constants.LearningTag.MATH):
				math_levels += 1
		story.check(math_levels == 1, "Zone %s has one arithmetic lesson, not several mandatory math lessons" % zone.id)
		for question: LearningQuestion in math.questions:
			var parts: PackedStringArray = question.text.split(" ")
			if not story.check(parts.size() == 3 and parts[0].is_valid_int() and parts[2].is_valid_int()
				and question.correct_answer.is_valid_int(), "Arithmetic uses one binary operation: " + question.text):
				continue
			var left: int = int(parts[0])
			var right: int = int(parts[2])
			var answer: int = int(question.correct_answer)
			var correct: bool = false
			if parts[1] == "×":
				multiplication_count += 1
				correct = index >= 3 and right >= 1 and right <= 9 and answer == left * right \
					and (left == 2 or (index == 4 and left == 5 and right <= 4))
			else:
				var limit: int = 10 if index == 0 else 20
				correct = left >= 0 and left <= limit and right >= 0 and right <= limit \
					and answer >= 0 and answer <= limit \
					and ((parts[1] == "+" and answer == left + right) or (parts[1] == "−" and answer == left - right))
			story.check(correct, "The result is correct and the example stays within the zone's light arithmetic: " + question.text)
		story.check(multiplication_count == (0 if index < 3 else (8 if index == 3 else 12)),
			"Among the first five islands, only Space and Necropolis introduce multiplication alongside familiar addition and subtraction")
		var boss: CampaignLevelData = zone.levels.back()
		var pool: Dictionary[LearningQuestion, LearningTopic] = DR.campaign.learning_questions(boss)
		var boss_math: int = 0
		for source: LearningTopic in pool.values():
			if source == math:
				boss_math += 1
		story.check(pool.size() == 96 and boss_math == 16,
			"Boss %s repeats six equal-size lessons; math is only one sixth of its question pool" % boss.id)


func _check_late_math_lesson(level_id: String) -> void:
	var level: CampaignLevelData = DR.level_by_id(level_id)
	for zone: ZoneData in PD.campaign.zones:
		for previous: CampaignLevelData in zone.levels:
			if previous == level:
				break
			PD.campaign.level_ratings[previous.id] = 1
		if zone.levels.has(level):
			break
	PD.player.max_health = 2000
	PD.player.strength = 1
	story.refresh_player()
	await story.open_map()
	await story.select_level(level_id)
	story.check(_card_topic() == "Тема: " + level.topic.title
		and story.map_ui.level_card.learning_summary.text == level.topic.description
		and _card_tags() == PackedStringArray(["Математика", "Счёт"]),
		"The late arithmetic card previews its assigned light lesson and math badges")
	_check_card_layout()
	await story.capture(level_id + "-card")
	await story.play_selected()
	var seen: Dictionary[String, bool] = {}
	var captured_multiplication: bool = false
	for index: int in 16:
		if not story.check(story.battle.state == Constants.BattleState.AWAITING_ANSWER,
			"The arithmetic battle remains active for its next independent answer"):
			break
		var question: LearningQuestion = story.battle.question
		story.check(story.battle.question_topic() == level.topic and not seen.has(question.id)
			and story.battle.options.size() == 3 and story.battle.options[0] != story.battle.options[1]
			and story.battle.options[0] != story.battle.options[2] and story.battle.options[1] != story.battle.options[2],
			"Every unseen arithmetic example has its own ID and three distinct numeric answer options")
		seen[question.id] = true
		if question.text.contains("×") and not captured_multiplication:
			await story.capture(level_id + "-multiplication")
			captured_multiplication = true
		await story.answer()
	story.check(seen.size() == 16 and captured_multiplication
		and story.battle.get_learning_progress().question_progress.size() == 16
		and PD.player.question_progress.is_empty(),
		"All sixteen examples, including multiplication, keep independent local history until the battle ends")


func _check_progressive_math_lessons() -> void:
	await story.reset_case("district_practices_times_three")
	await _check_progressive_math_lesson("district_math", {
		"На трёх рукавах по 3 полоски. Сколько полосок всего?": "9",
		"У трёх корешей по 8 монет. Сколько монет всего?": "24",
		"В трёх подъездах по 9 окон. Сколько окон всего?": "27",
	})
	await story.reset_case("lava_practices_times_four")
	await _check_progressive_math_lesson("lava_math", {
		"На четырёх тропах по 4 фонаря. Сколько фонарей всего?": "16",
		"В четырёх корзинах по 8 угольков. Сколько угольков всего?": "32",
		"Для каждого из четырёх мостиков взяли по 9 плит. Сколько плит всего?": "36",
	})
	await story.reset_case("dinosaur_gym_practices_times_five")
	await _check_progressive_math_lesson("dinosaurs_math", {
		"На пяти стойках по 5 блинов для штанги. Сколько блинов всего?": "25",
		"Каждый из пяти рапторов сделал по 7 повторений. Сколько повторений всего?": "35",
		"Каждый из пяти трицератопсов съел по 9 листьев. Сколько листьев всего?": "45",
	})
	await story.reset_case("winter_resort_practices_times_six")
	await _check_progressive_math_lesson("ice_math", {
		"На шести столах по 6 чашек. Сколько чашек всего?": "36",
		"С шести пляжных зонтов свисает по 7 сосулек. Сколько сосулек всего?": "42",
		"Каждый из шести спасателей выдал по 9 браслетов. Сколько браслетов всего?": "54",
	})


func _check_progressive_math_lesson(level_id: String, expected: Dictionary[String, String]) -> void:
	for previous: CampaignLevelData in DR.campaign.all_levels():
		if previous.id == level_id:
			break
		PD.campaign.level_ratings[previous.id] = 1
	story.prepare_single_wave(level_id, [StoryBattle.enemy(15)], 0)
	var topic: LearningTopic = DR.level_by_id(level_id).topic
	var independent: int = 0
	# Previously learned questions make the three untested examples appear first,
	# without changing the real authored pool or the live picker's state.
	for question: LearningQuestion in topic.questions:
		if expected.has(question.text):
			independent += 1
		else:
			_seed(topic, question, 3, 3, 100)
	if not story.check(independent == 3, "The authored lesson contains all three independently specified multiplication problems: " + level_id):
		return
	story.refresh_player()
	await story.open_map()
	await story.select_level(level_id)
	story.check(_card_topic() == "Тема: " + topic.title
		and story.map_ui.level_card.learning_summary.text == topic.description
		and _card_tags() == PackedStringArray(["Математика", "Счёт"]),
		"The real map card explains the island's multiplication topic and retains its math badges")
	_check_card_layout()
	await story.capture(level_id + "-progression-card")
	await story.play_selected()
	var seen: Dictionary[String, bool] = {}
	for index: int in 3:
		if not story.check(story.battle.state == Constants.BattleState.AWAITING_ANSWER,
			"The short arithmetic encounter awaits the next real answer"):
			return
		var question: LearningQuestion = story.battle.question
		if not story.check(expected.has(question.text), "Untested multiplication is offered before learned review questions"):
			return
		story.check(story.battle.question_topic() == topic and not seen.has(question.id)
			and question.correct_answer == expected[question.text]
			and story.battle_ui.prompt_label.text == question.text
			and story.battle_ui.answers.buttons[story.battle.correct_slot].text == expected[question.text],
			"The real multiplication prompt and answer match the independently calculated product: " + question.text)
		seen[question.id] = true
		var answers: BattleAnswers = story.battle_ui.answers
		var distinct: Dictionary[String, bool] = {}
		for button: Button in answers.buttons:
			distinct[button.text] = true
			story.check(button.text.is_valid_int() and answers.get_global_rect().encloses(button.get_global_rect()),
				"Numeric options, including products above twenty, fit the actual answer controls")
		story.check(distinct.size() == 3, "Multiplication offers three different numeric options")
		await story.capture("%s-product-%s" % [level_id, question.correct_answer])
		await story.answer()
	story.check(seen.size() == 3 and story.battle.state == Constants.BattleState.VICTORY
		and PD.campaign.level_ratings[level_id] == 3,
		"Three real correct answers finish the short wave and award the lesson's normal perfect rating")
	for question_id: String in seen:
		story.check(PD.player.question_progress.has(question_id)
			and PD.player.question_progress[question_id].shown_count == 1
			and PD.player.question_progress[question_id].correct_count == 1,
			"A new multiplication problem commits its own first correct check without inheriting older question history")


func _check_answer_and_correction() -> void:
	var path: String = story.save_fixture()
	var prepared: LearningTopic = DR.level_by_id("forest_nouns").topic
	story.check(prepared == DR.learning_topics["forest_nouns"],
		"The noun level explicitly assigns its learning topic in its resource")
	await story.open_map()
	await story.select_level("forest_nouns")
	story.check(story.map_ui.level_card.learning_summary.text == prepared.description
		and _card_topic() == "Тема: " + prepared.title, "The level card previews the exact prepared topic and its content description")
	story.check(PD.player.topic_last_practiced_at.is_empty(), "Opening a topic card is not practice")
	await story.play_selected()
	story.check(story.battle.question_topic() == prepared, "Starting the battle uses the topic assigned to its level and shown on its card")
	var question: LearningQuestion = story.battle.question
	var original_options: Array[String] = story.battle.options.duplicate()
	var wrong_slot: int = (story.battle.correct_slot + 1) % 3
	var saved_text: String = FileAccess.get_file_as_string(path)
	story.press(story.battle_ui.answers.buttons[wrong_slot])
	story.check(story.battle_ui.prompt_label.text == question.text
		and story.battle_ui.answers.buttons[story.battle.correct_slot].modulate == Color.WHITE,
		"A mistake marks only the selected option without showing or highlighting the correct answer")
	var saved: Dictionary = SD.read_progress_file(path)
	story.check(story.battle.state == Constants.BattleState.RESOLVING
		and saved.player.question_progress.is_empty() and PD.player.question_progress.is_empty()
		and saved.player.topic_last_practiced_at.is_empty() and PD.player.topic_last_practiced_at.is_empty()
		and FileAccess.get_file_as_string(path) == saved_text,
		"An answer changes neither the player history nor the save file while the battle is running")
	var local: Dictionary = story.battle.get_learning_progress()
	var checked_at: int = local.question_progress[question.id].last_checked_at
	story.check(checked_at > 0 and local.question_progress[question.id].shown_count == 1
		and local.question_progress[question.id].correct_count == 0
		and local.topic_last_practiced_at[prepared.id] == checked_at,
		"The picker alone records the failed check and its source-topic practice date")
	SB.answer_selected.emit(wrong_slot)
	story.check(story.battle.get_learning_progress().question_progress[question.id].shown_count == 1
		and FileAccess.get_file_as_string(path) == saved_text, "Duplicate answer input during playback cannot record another answer")
	await story.battle_idle()
	story.check(story.battle.question == question and not story.battle.answer_revealed
		and story.battle.options == original_options and story.battle_ui.prompt_label.text == question.text
		and story.battle_ui.answers.buttons[story.battle.correct_slot].modulate == Color.WHITE,
		"A mistake keeps the same question and options for another attempt without revealing the answer")
	story.check(story.battle_ui.prompt_label.tooltip_text == "0% · 0 из 1",
		"The battle UI reads the picker's current history rather than the unmodified player profile")
	await story.capture("learning-retry")
	await story.answer()
	local = story.battle.get_learning_progress()
	story.check(story.battle.question != question and local.question_progress[question.id].shown_count == 1
		and local.question_progress[question.id].correct_count == 0
		and local.question_progress[question.id].last_checked_at == checked_at
		and PD.player.question_progress.is_empty() and SD.read_progress_file(path).player.question_progress.is_empty(),
		"A successful retry advances locally without replacing the failed first attempt or saving unfinished learning")
	var before_restart: Dictionary = PD.player.serialize()
	await _pause_action("RestartButton")
	await story.battle_idle()
	story.check(PD.player.serialize() == before_restart and story.battle.get_learning_progress().question_progress.is_empty(),
		"Restarting an unfinished battle discards its local answers and starts from the last saved history")
	story.check(story.battle.question_topic() == prepared,
		"Restarting an unfinished battle keeps its level's assigned topic")
	var missed: LearningQuestion = story.battle.question
	var missed_topic: LearningTopic = story.battle.question_topic()
	var actions: int = 0
	while story.battle.state == Constants.BattleState.AWAITING_ANSWER and actions < 10:
		await story.answer(false)
		actions += 1
	story.check(story.battle.state == Constants.BattleState.DEFEAT
		and PD.player.question_progress[missed.id].shown_count == 1
		and PD.player.question_progress[missed.id].correct_count == 0
		and PD.player.question_progress.size() == 1,
		"Defeat applies the picker's final history once, without the discarded attempt or corrections")
	story.check(story.battle.level_data.topic == prepared,
		"Defeat never changes the level's assigned topic")
	story.check(not SD.read_progress_file(path).player.has("next_topic_id")
		and not SD.read_progress_file(path).campaign.has("current_zone_id"),
		"Fixed topic assignments require no next-topic or current-zone fields in the save")
	var restored: PlayerData = PlayerData.new()
	restored.restore(SD.read_progress_file(path).player, PD.campaign, DR.items, DR.skills)
	story.check(restored.serialize().question_progress == PD.player.serialize().question_progress
		and restored.topic_last_practiced_at == PD.player.topic_last_practiced_at,
		"The saved final history restores with exactly the same counters and practice dates")
	SD.enabled = false
	var output: Array[String] = []
	var exit_code: int = OS.execute(OS.get_executable_path(), PackedStringArray([
		"--headless", "--quit-after", "6000", "--path", ProjectSettings.globalize_path("res://"),
		"res://tests/campaign/practice_learning.tscn", "--", "--test-profile",
		"--restore-learning-fixture=" + path, "--topic-id=" + missed_topic.id, "--question-id=" + missed.id]), output, true)
	for line: String in output:
		print(line)
	story.check(exit_code == 0 and str(output).contains("PASS practice_learning"),
		"A fresh process restores the history saved at battle completion")
	var before_retry: Dictionary = PD.player.serialize()
	await story.click(story.result_dialog().retry_button)
	await story.battle_idle()
	story.check(PD.player.serialize() == before_retry and story.battle.question_topic() == prepared,
		"Retrying after defeat preserves history and uses the same assigned topic")


func _check_victory_progress() -> void:
	story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(10)], 0)
	var other: LearningTopic = DR.learning_topics["space_nouns"]
	_seed(other, other.questions[0], 10, 8, 100)
	await story.open_map()
	await story.select_level("forest_nouns")
	await story.play_selected()
	var before: Dictionary = PD.player.serialize()
	await story.answer()
	story.check(PD.player.serialize().question_progress == before.question_progress
		and PD.player.topic_last_practiced_at == before.topic_last_practiced_at,
		"Correct answers also remain local until the battle finishes")
	await story.answer()
	story.check(story.battle.waves_completed == 1 and story.battle.state == Constants.BattleState.VICTORY,
		"The second correct answer finishes the single wave before learning history is committed")
	var expected: PlayerData = PlayerData.new()
	expected.set_learning_progress(story.battle.get_learning_progress())
	story.check(PD.player.serialize().question_progress == expected.serialize().question_progress
		and PD.player.topic_last_practiced_at == expected.topic_last_practiced_at
		and PD.player.question_progress[other.questions[0].id].shown_count == 10
		and PD.player.question_progress[other.questions[0].id].correct_count == 8
		and PD.player.topic_last_practiced_at[other.id] == 100,
		"Victory applies the complete picker result and preserves unrelated pre-battle history")


func _check_unfinished_exit() -> void:
	var prepared: LearningTopic = DR.level_by_id("forest_nouns").topic
	await story.open_map()
	await story.select_level("forest_nouns")
	await story.play_selected()
	await story.answer(false)
	story.check(not story.battle.get_learning_progress().question_progress.is_empty()
		and PD.player.question_progress.is_empty(), "An unfinished battle has local answers but no committed history")
	await _pause_action("MapButton")
	await story.until(func() -> bool:
		return get_tree().current_scene is BaseLevel and not (get_tree().current_scene as BaseLevel).in_battle,
		"The pause menu returns from the unfinished battle to the map")
	story.check(PD.player.question_progress.is_empty() and PD.player.topic_last_practiced_at.is_empty(),
		"Leaving an unfinished battle discards its answers instead of committing its progress")
	story.map = get_tree().current_scene as BaseLevel
	story.map_ui = story.map.ui as MapUI
	story.map_canvas = story.map.get_node("%MapWorld") as MapCanvas
	await story.select_level("forest_nouns")
	story.check(_card_topic() == "Тема: " + prepared.title,
		"Returning after an unfinished exit shows the level's same assigned topic")


func _check_topic_feedback() -> void:
	var topic: LearningTopic = DR.learning_topics["forest_nouns"]
	var now: int = int(Time.get_unix_time_from_system())
	_seed(topic, topic.questions[0], 10, 8, now - 8 * 86400)
	PD.campaign.level_ratings["forest_nouns"] = 1
	await story.open_map()
	await story.select_level("forest_nouns")
	var card: MapLevelCard = story.map_ui.level_card
	var prepared: LearningTopic = DR.level_by_id("forest_nouns").topic
	story.check(card.learning_summary.text == prepared.description and _card_topic() == "Тема: " + prepared.title,
		"The card shows the level's assigned lesson instead of a generic zone label")
	story.check(_card_tags() == PackedStringArray(["Английский", "Существительные"]),
		"The prepared noun topic has separate subject and part-of-speech badges")
	story.check(card.best_stars.value == 1, "Learning accuracy does not change the fixture's completion stars")
	await story.capture("learning-topic-progress")
	await story.click(card.close_button)
	await story.select_level("forest_adjectives")
	var adjectives: LearningTopic = DR.level_by_id("forest_adjectives").topic
	story.check(_card_topic() == "Тема: " + adjectives.title and card.learning_summary.text == adjectives.description,
		"Choosing the adjective level switches the card to that level's own topic")
	story.check(_card_tags() == PackedStringArray(["Английский", "Прилагательные"]),
		"The adjective level shows adjective badges rather than the previous noun topic's badges")
	story.refresh_player()
	await story.frames()
	story.check(_card_topic() == "Тема: " + adjectives.title,
		"A profile notification cannot replace the selected level's topic")
	await story.click(card.close_button)
	await story.select_level("forest_verbs")
	story.check(not card.learning_summary.visible and card.learning_summary.text.is_empty()
		and not card.learning_title.visible and card.learning_title.text.is_empty()
		and not card.topic_tags.visible and _card_tags().is_empty(),
		"Locked lesson cards do not reveal learning content or history")


func _check_ocean_card() -> void:
	for zone: ZoneData in [DR.zones["forest"], DR.zones["robots"]]:
		for level: CampaignLevelData in zone.levels:
			PD.campaign.level_ratings[level.id] = 1
	PD.campaign.last_level_id = "ocean_nouns"
	PD.campaign.visited_zone_ids = ["forest", "robots", "ocean"]
	PD.restore(PD.serialize())
	await story.open_map()
	await story.select_level("ocean_nouns")
	var card: MapLevelCard = story.map_ui.level_card
	story.check(_card_topic() == "Тема: Коралловый риф"
		and _card_tags() == PackedStringArray(["Английский", "Существительные"]),
		"Coral Reef names the concrete topic and shows English and noun badges")
	story.check(card.learning_summary.text == "Учи английские названия морских обитателей и предметов: рыба, краб, ракушка, лодка. Переводи с русского на английский."
		and card.learning_summary.text != DR.level_by_id("ocean_nouns").topic.instruction,
		"Coral Reef explains the vocabulary and translation direction instead of only saying Find a translation")
	_check_card_layout()
	await story.capture("learning-ocean-nouns")


func _check_adjective_card() -> void:
	PD.campaign.level_ratings["forest_nouns"] = 1
	await story.open_map()
	await story.select_level("forest_adjectives")
	story.check(_card_topic() == "Тема: Большие и маленькие"
		and _card_tags() == PackedStringArray(["Английский", "Прилагательные"]),
		"The adjective level displays its own topic and fixed adjective badges")
	story.check(story.map_ui.level_card.learning_summary.text.contains("размере, цвете и свойствах"),
		"An adjective description explains what the player will practice")
	_check_card_layout()
	await story.capture("learning-adjectives")


func _check_math_card() -> void:
	for id: String in ["forest_nouns", "forest_adjectives", "forest_verbs"]:
		PD.campaign.level_ratings[id] = 1
	await story.open_map()
	await story.select_level("forest_math")
	story.check(_card_topic() == "Тема: Лесные запасы"
		and _card_tags() == PackedStringArray(["Математика", "Счёт"]),
		"The arithmetic level has a fixed math topic and its own tags")
	story.check(story.map_ui.level_card.learning_summary.text == "Тренируй сложение и вычитание в пределах десяти. Решай пример и выбирай правильное число.",
		"An arithmetic card describes the actual operations and range")
	_check_card_layout()
	await story.capture("learning-math")


func _check_card_layout() -> void:
	var card: MapLevelCard = story.map_ui.level_card
	var bounds: Rect2 = card.get_global_rect()
	story.check(bounds.encloses(card.learning_title.get_global_rect())
		and bounds.encloses(card.learning_summary.get_global_rect())
		and bounds.encloses(card.topic_tags.get_global_rect())
		and bounds.encloses(card.play_button.get_global_rect()),
		"The topic title, badges, description and Play button stay inside the card")
	var fills: Array[Color] = []
	var outlines: Array[Color] = []
	for child: Node in card.topic_tags.get_children():
		var tag: TopicTag = child as TopicTag
		story.check(card.topic_tags.get_global_rect().encloses(tag.get_global_rect()),
			"Topic badges flow within the available card width")
		var style: StyleBoxFlat = tag.get_theme_stylebox("normal") as StyleBoxFlat
		if story.check(style != null and style.border_width_left == 2 and style.border_width_top == 2
			and style.border_width_right == 2 and style.border_width_bottom == 2
			and style.corner_radius_top_left >= 20 and style.content_margin_left >= 16
			and style.bg_color.a == 1.0 and style.border_color.a == 1.0,
			"Each topic tag has a filled rounded badge with a visible outline and text padding"):
			story.check(not fills.has(style.bg_color) and not outlines.has(style.border_color)
				and tag.get_theme_color("font_color").get_luminance() < 0.4,
				"Different tags have different fill and outline colors with dark readable text")
			fills.append(style.bg_color)
			outlines.append(style.border_color)


func _check_boss_pool() -> void:
	story.prepare_single_wave("forest_boss", [StoryBattle.enemy(5)], 0)
	var forest: ZoneData = DR.zones["forest"]
	for level: CampaignLevelData in forest.levels:
		if not level.is_boss:
			PD.campaign.level_ratings[level.id] = 1
	story.refresh_player()
	await story.open_map()
	await story.select_level("forest_boss")
	story.check(_card_topic() == "Повторение тем зоны" and _card_tags() == PackedStringArray(["Повторение"])
		and story.map_ui.level_card.learning_summary.text.contains("Случайные вопросы из всех тем этой зоны"),
		"The boss card explains a random review of its zone, not a separate boss topic")
	_check_card_layout()
	await story.capture("learning-boss-card")
	await story.play_selected()
	var expected_ids: PackedStringArray = ["forest_nouns", "forest_adjectives", "forest_verbs", "forest_math", "forest_quiz", "forest_gaps"]
	var source_ids: Dictionary[String, bool] = {}
	for source: LearningTopic in story.battle.question_pool.values():
		source_ids[source.id] = true
	story.check(story.battle.level_data.topic == null and story.battle.question_pool.size() == 96 and source_ids.size() == 6
		and source_ids.keys().all(func(id: String) -> bool: return expected_ids.has(id)),
		"The actual boss receives a ready pool from all six ordinary zone topics and no synthetic boss topic")
	var source: LearningTopic = story.battle.question_topic()
	var question: LearningQuestion = story.battle.question
	story.check(expected_ids.has(source.id) and source.questions.has(question),
		"The displayed boss question belongs to one of the six ordinary lessons in this zone")
	for option: String in story.battle.options:
		story.check(source.questions.any(func(candidate: LearningQuestion) -> bool: return candidate.correct_answer == option),
			"Boss answer options come from the question's own full source topic")
	await story.answer()
	story.check(story.battle.state == Constants.BattleState.VICTORY and story.battle.waves_completed == 1
		and PD.campaign.is_zone_completed(forest) and PD.campaign.level_ratings["forest_boss"] == 3,
		"A correct answer from the mixed zone pool completes the prepared wave and awards the boss's three stars")
	story.check(not PD.player.topic_last_practiced_at.has("forest_review")
		and PD.player.topic_last_practiced_at.size() == 1 and PD.player.topic_last_practiced_at.has(source.id)
		and PD.player.question_progress[question.id].correct_count == 1,
		"The boss answer updates its actual source topic and question rather than creating a separate boss history")
	var pool: Dictionary[LearningQuestion, LearningTopic] = story.battle.question_pool.duplicate()
	await story.click(story.result_dialog().retry_button)
	await story.battle_idle()
	story.check(story.battle.question_pool == pool,
		"A retry after the boss victory repeats the same zone pool, not topics from another zone")
	await _pause_action("RestartButton")
	await story.battle_idle()
	story.check(story.battle.question_pool == pool,
		"Restarting a boss rebuilds the same ready question pool")
	await story.capture("learning-boss-question")


func _check_level_replay() -> void:
	var forest: ZoneData = DR.zones["forest"]
	var robots: ZoneData = DR.zones["robots"]
	for level: CampaignLevelData in forest.levels:
		PD.campaign.level_ratings[level.id] = 3
	PD.campaign.visited_zone_ids = [forest.id, robots.id]
	PD.campaign.last_level_id = "robots_nouns"
	for level: CampaignLevelData in robots.levels:
		if level.topic != null:
			for question: LearningQuestion in level.topic.questions:
				_seed(level.topic, question, 5, 4, 100)
	story.refresh_player()
	var saved: Dictionary = PD.serialize()
	PD.restore(saved)
	story.check(PD.serialize() == saved, "Loading learned material adds no next-topic or scheduling fields to the save")
	await story.open_map()
	await story.select_level("robots_nouns")
	var assigned: LearningTopic = DR.level_by_id("robots_nouns").topic
	story.check(_card_topic() == "Тема: " + assigned.title
		and story.map_ui.level_card.learning_summary.text == assigned.description,
		"Even when all local topics are learned, the card keeps the selected level's own topic")
	await story.capture("learning-fixed-topic-replay")
	await story.play_selected()
	for index: int in 6:
		story.check(story.battle.question_topic() == assigned and assigned.questions.has(story.battle.question),
			"A learned ordinary level keeps every question in its assigned topic, including the fifth")
		await story.answer()


func _check_codex_topics() -> void:
	var topic: LearningTopic = DR.learning_topics["forest_nouns"]
	var untouched: LearningTopic = DR.learning_topics["forest_adjectives"]
	var started: LearningTopic = DR.learning_topics["forest_verbs"]
	var single: LearningTopic = DR.learning_topics["forest_math"]
	var locked: LearningTopic = DR.learning_topics["ocean_nouns"]
	var now: int = int(Time.get_unix_time_from_system())
	PD.campaign.level_ratings["forest_nouns"] = 1
	PD.campaign.level_ratings["forest_adjectives"] = 1
	PD.campaign.level_ratings["forest_verbs"] = 1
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
	if not story.check(codex != null and get_tree().paused, "The map opens the codex through its modal manager"):
		return
	var entry_scroll: ScrollContainer = codex.get_node("%EntryScroll") as ScrollContainer
	story.check(entry_scroll.is_ancestor_of(codex.get_node("%EnemyPortrait"))
		and entry_scroll.is_ancestor_of(codex.get_node("%EnemyStats"))
		and entry_scroll.is_ancestor_of(codex.get_node("%EnemyName"))
		and entry_scroll.is_ancestor_of(codex.get_node("%EnemyDescription"))
		and entry_scroll.is_ancestor_of(codex.get_node("%Skills"))
		and entry_scroll.find_children("*", "ScrollContainer", true, false).is_empty(),
		"The enemy portrait, stats, description and skills share one scroll without nested text or skill scrolling")
	var tabs: TabContainer = codex.get_node("%Tabs") as TabContainer
	story.check(tabs.current_tab == 0 and tabs.get_tab_title(0) == "Противники" and tabs.get_tab_title(1) == "Темы",
		"The codex keeps enemies on its first tab and has a separate learning topics tab")
	var panel: StyleBoxFlat = tabs.get_theme_stylebox("panel") as StyleBoxFlat
	story.check(panel != null and panel.corner_radius_top_left > 0
		and panel.corner_radius_top_left == panel.corner_radius_top_right
		and panel.corner_radius_top_left == panel.corner_radius_bottom_left
		and panel.corner_radius_top_left == panel.corner_radius_bottom_right,
		"Both codex pages share a background with four equally rounded corners")
	await _select_tab(tabs, 1)
	var row: LearningTopicRow = _topic_row(codex, topic.id)
	if story.check(row != null and row.is_visible_in_tree(), "The topics tab includes the current campaign's learning topic"):
		story.check(row.title.text == "Лесная тропинка"
			and row.answers.text == "9 из 12 (75%)"
			and row.questions.text == str(topic.questions.size()) and row.status.text == "В процессе"
			and row.status.theme_type_variation == &"CatalogStatusLearning",
			"A topic card shows total questions and one correct-answer cell with the percentage in parentheses")
		var entries: VBoxContainer = codex.get_node("%TopicEntries") as VBoxContainer
		story.check(is_equal_approx(row.size.x, entries.size.x)
			and row.get_theme_stylebox("panel") is StyleBoxFlat,
			"Each topic is a full-width card using the shared catalog panel style")
		story.check(row.title.get_global_rect().end.x <= row.questions.global_position.x
			and row.questions.get_global_rect().end.x <= row.answers.global_position.x
			and row.answers.get_global_rect().end.x <= row.status.global_position.x
			and row.get_global_rect().encloses(row.title.get_global_rect())
			and row.get_global_rect().encloses(row.status.get_global_rect())
			and row.get_global_rect().encloses(row.questions.get_global_rect())
			and row.get_global_rect().encloses(row.answers.get_global_rect()),
			"All columns and the status fit inside their card without overlap")
		var badge: StyleBoxFlat = row.status.get_theme_stylebox("normal") as StyleBoxFlat
		story.check(badge != null and badge.corner_radius_top_left > 0
			and badge.bg_color.r > badge.bg_color.b
			and row.status.size.y < row.size.y and row.status.size.x < 320.0,
			"An in-progress status is a compact rounded yellow badge rather than a full-cell background")
		var questions_heading: Label = codex.get_node("%QuestionsHeading") as Label
		var answers_heading: Label = codex.get_node("%AnswersHeading") as Label
		var status_heading: Label = codex.get_node("%StatusHeading") as Label
		story.check(answers_heading.text == "Правильных ответов"
			and questions_heading.text == "Вопросов"
			and status_heading.text == "Статус"
			and is_equal_approx(questions_heading.global_position.x, row.questions.global_position.x)
			and is_equal_approx(answers_heading.global_position.x, row.answers.global_position.x)
			and is_equal_approx(status_heading.global_position.x, row.status.global_position.x),
			"The question count, combined correct-answer column and status line up with their headings")
	var empty: LearningTopicRow = _topic_row(codex, untouched.id)
	if story.check(empty != null, "The codex includes available topics without any independent answers"):
		story.check(empty.title.text == "Большие и маленькие"
			and empty.answers.text == "—" and empty.answers.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER
			and empty.questions.text == str(untouched.questions.size()) and empty.status.text == "В процессе"
			and empty.status.theme_type_variation == &"CatalogStatusLearning"
			and empty.answers.tooltip_text == "Нет ответов"
			and empty.accessibility_name.contains("нет ответов"),
			"Available topics without answers are in progress with a yellow badge and a centered dash")
		if row != null:
			story.check(is_equal_approx(row.size.x, empty.size.x)
				and is_equal_approx(row.answers.global_position.x, empty.answers.global_position.x),
				"Card widths and numeric columns remain aligned across topics with different titles and history")
	var reinforced: LearningTopicRow = _topic_row(codex, started.id)
	if story.check(reinforced != null, "The codex includes a topic with repeated checks of every question"):
		story.check(reinforced.status.text == "Выучено" and reinforced.status.theme_type_variation == &"CatalogStatusLearned"
			and reinforced.questions.text == str(started.questions.size())
			and reinforced.answers.text == "%d из %d (80%%)" % [4 * started.questions.size(), 5 * started.questions.size()],
			"A reinforced topic shows correct answers out of all attempts with the percentage in the same cell")
	var one_answer: LearningTopicRow = _topic_row(codex, single.id)
	if story.check(one_answer != null, "The codex includes a topic with just one correct answer"):
		story.check(one_answer.answers.text == "1 из 1 (100%)"
			and one_answer.questions.text == str(single.questions.size()) and one_answer.status.text == "В процессе",
			"One correct answer does not claim a whole topic is well reinforced")
	var hidden: LearningTopicRow = _topic_row(codex, locked.id)
	if story.check(hidden != null, "The codex reserves a concealed entry for a locked campaign topic"):
		story.check(hidden.title.text == "???" and not hidden.answers.visible
			and hidden.status.visible and not hidden.questions.visible
			and hidden.answers.text.is_empty()
			and hidden.status.text == "Закрыта" and hidden.questions.text.is_empty()
			and hidden.status.theme_type_variation == &"CatalogStatusLocked"
			and hidden.answers.tooltip_text.is_empty() and hidden.accessibility_name == "???, Закрыта",
			"A locked topic shows question marks and its closed status without leaking statistics")
		if row != null:
			story.check(is_equal_approx(hidden.status.global_position.x, row.status.global_position.x),
				"The closed status stays in the same last column when numeric cells are hidden")
	var locally_locked: LearningTopicRow = _topic_row(codex, "forest_quiz")
	story.check(locally_locked != null and locally_locked.title.text == "???" and locally_locked.status.text == "Закрыта",
		"A topic stays concealed until its assigned level opens, even inside an already available zone")
	story.check(_topic_row(codex, "english_basics") == null and _topic_row(codex, "forest_nouns_master") == null
		and _topic_row(codex, "forest_review") == null,
		"The codex includes only assigned level topics, not library variants or a separate boss topic")
	var scroll: ScrollContainer = codex.get_node("%TopicsScroll") as ScrollContainer
	story.check(scroll.get_v_scroll_bar().max_value > scroll.size.y, "The full topics catalog remains vertically scrollable")
	await story.capture("learning-codex-topics")
	await _select_tab(tabs, 0)
	story.check((codex.get_node("%EnemyName") as Label).text == "???", "Switching tabs preserves enemy discovery concealment")
	await story.capture("learning-codex-enemies")
	await story.click(codex.get_node("%CloseButton") as Button)
	story.check(not story.map.dialog_manager.is_open and not get_tree().paused and PD.serialize() == before,
		"Browsing both codex tabs changes no learning or campaign state and returns control to the map")


func _select_tab(tabs: TabContainer, index: int) -> void:
	var bar: TabBar = tabs.get_tab_bar()
	await story.click_at(bar.get_global_transform_with_canvas() * bar.get_tab_rect(index).get_center())
	story.check(tabs.current_tab == index, "A real tab click selects the requested codex page")


func _topic_row(codex: BaseDialog, topic_id: String) -> LearningTopicRow:
	var entries: VBoxContainer = codex.get_node("%TopicEntries") as VBoxContainer
	for child: Node in entries.get_children():
		var row: LearningTopicRow = child as LearningTopicRow
		if row.topic_id == topic_id:
			return row
	return null


func _check_fresh_process(path: String, topic_id: String, question_id: String) -> void:
	var allowed: String = ProjectSettings.globalize_path("res://temp/ui-review/save-fixtures/")
	if not story.check(path.begins_with(allowed) and path.get_file().begins_with("story_")
		and path.simplify_path() == path and DR.learning_topics.has(topic_id)
		and DR.learning_topics[topic_id].has_question(question_id), "Child reads only an explicit isolated learning fixture"):
		return
	PD.restore(SD.read_progress_file(path))
	story.check(PD.player.question_progress.has(question_id) and PD.player.question_progress[question_id].shown_count == 1
		and PD.player.question_progress[question_id].correct_count == 0
		and PD.player.question_progress[question_id].last_checked_at > 0, "A fresh process retains the missed check, not a successful correction")
	await story.open_map()
	await story.select_level("forest_nouns")
	story.check(_card_topic() == "Тема: Лесная тропинка"
		and DR.level_by_id("forest_nouns").topic.id == topic_id,
		"A fresh process shows the same fixed level topic despite its restored answer history")
	await story.click(story.map_ui.level_card.close_button)
	await story.click(story.map_ui.codex_button)
	var codex: BaseDialog = story.map.dialog_manager.current_dialog
	if story.check(codex != null, "A fresh process can open the codex with restored learning history"):
		await _select_tab(codex.get_node("%Tabs") as TabContainer, 1)
		var row: LearningTopicRow = _topic_row(codex, topic_id)
		story.check(row.answers.text == "0 из 1 (0%)",
			"The codex restores the missed first attempt without counting retries")
		await story.click(codex.get_node("%CloseButton") as Button)


func _pause_action(button_name: String) -> void:
	await story.click(story.battle_ui.menu_button)
	var pause: BaseDialog = story.battle.dialog_manager.current_dialog
	if story.check(pause != null and get_tree().paused, "The actual pause menu opens"):
		await story.click(pause.get_node("%" + button_name) as Button)


func _card_topic() -> String:
	return story.map_ui.level_card.learning_title.text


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
