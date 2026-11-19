extends Node

# --- Constants ---

# Independent solutions for word problems, rather than trusting the answer column.
const WORD_PROBLEMS: Dictionary[String, String] = {
	"В 3 коробках по 4 мяча. Сколько мячей?": "3 * 4",
	"Было 35 монет, потратили 18. Сколько осталось?": "35 - 18",
	"У 5 роботов по 2 колеса. Сколько колёс?": "5 * 2",
	"24 яблока и ещё 19. Сколько всего?": "24 + 19",
	"В 6 рядах по 5 деревьев. Сколько деревьев?": "6 * 5",
	"Было 62 детали, взяли 28. Сколько осталось?": "62 - 28",
	"У 4 пауков по 8 ног. Сколько ног?": "4 * 8",
	"Было 47 книг, привезли 26. Сколько стало?": "47 + 26",
	"В 7 коробках по 8 мячей. Сколько всего?": "7 * 8",
	"Было 95 монет, потратили 37. Сколько осталось?": "95 - 37",
	"Привезли 48 книг и ещё 37. Сколько всего?": "48 + 37",
	"В 9 рядах по 6 деревьев. Сколько всего?": "9 * 6",
	"В 7 коробках по 8 мячей. 19 отдали. Сколько осталось?": "7 * 8 - 19",
	"Было 95 монет. Потратили 37, нашли 28. Сколько стало?": "95 - 37 + 28",
	"Привезли 48 и 37 книг. 26 раздали. Сколько осталось?": "48 + 37 - 26",
	"В 9 рядах по 6 деревьев. Посадили ещё 17. Сколько стало?": "9 * 6 + 17",
}
const NUMBER_WORDS: Dictionary[String, String] = {
	"Один плюс ноль — это ___.": "one",
	"В одной паре ___ предмета.": "two",
	"У треугольника ___ стороны.": "three",
	"У квадрата ___ стороны.": "four",
	"Два плюс три — это ___.": "five",
	"Три плюс три — это ___.": "six",
	"В неделе ___ дней.": "seven",
	"Четыре плюс четыре — это ___.": "eight",
	"Девять плюс три — это ___.": "twelve",
	"Двадцать минус семь — это ___.": "thirteen",
	"Три умножить на пять — это ___.": "fifteen",
	"Четыре умножить на четыре — это ___.": "sixteen",
	"Семь плюс восемь минус три — это ___.": "twelve",
	"Четыре умножить на четыре минус три — это ___.": "thirteen",
	"Три умножить на шесть минус три — это ___.": "fifteen",
	"Двадцать минус восемь плюс четыре — это ___.": "sixteen",
}

# --- State ---

var _checks: int = 0
var _failures: int = 0
var _questions: int = 0
var _last_turn: BattleTurn
var _arithmetic: RegEx = RegEx.new()


# --- Lifecycle ---

func _ready() -> void:
	if SD.enabled:
		push_error("Use -- --test-profile to protect real saves.")
		get_tree().quit(1)
		return
	_arithmetic.compile("^[0-9 +×−()]+$")
	_run.call_deferred()


# --- Private ---

func _run() -> void:
	var lessons: Array[CampaignLevelData] = []
	for lesson: CampaignLevelData in DR.campaign.all_levels():
		if lesson.topic_tag.begins_with("Математика"):
			lessons.append(lesson)
			_test_deck(lesson.deck)
	_check(lessons.size() == 5, "Exactly one live math lesson per zone; Necropolis gaps and boss remain verbal")
	_test_deck(load("res://tests/fixtures/math_deck.tres"))
	# A real level/HUD pair: click the button with the computed result,
	# rather than selecting the sampler's supposedly correct object.
	var controller: BattleLevel = load(Constants.BATTLE_SCENE).instantiate()
	controller.use_campaign_selection = false
	controller.use_profile_skills = false
	controller.use_profile_equipment = false
	controller.record_rewards = false
	# This solver completes presentation synchronously; no animation scene is needed.
	controller.get_node("Arena").free()
	add_child(controller)
	var hud: BattleUI = controller.ui
	SB.turn_started.connect(func(turn: BattleTurn) -> void: _last_turn = turn)
	for lesson: CampaignLevelData in lessons:
		for choices: int in 4:
			# This tests solutions, HUD input and repeat questions, not late-game
			# survival without equipment. Keep the reference fight/deck independent.
			var config: BattleData = DR.level_by_id("meadow").create_encounter()
			config.deck = lesson.deck
			controller.start(config, StateFixture.default_skills(), DR.player_template.skill_slots)
			var safety: int = 0
			while not controller.session.is_finished() and safety < 120:
				safety += 1
				var session: BattleSession = controller.session
				_check(not session.choose_challenge((choices & 1) != 0) and session.question_deck == lesson.deck,
					"Legacy accept/decline requests never switch the live math deck")
				var expected: String = _expected(session.entry.prompt)
				var buttons: Array[Button] = hud.answers.buttons
				var correct: int = -1
				var matches: int = 0
				for index: int in buttons.size():
					if buttons[index].text == expected:
						correct = index
						matches += 1
				_check(hud.prompt_label.text == session.entry.prompt and matches == 1,
					"Visible question has exactly one true solution: %s; expected %s; buttons %s" % [session.entry.prompt, expected, buttons.map(func(button: Button) -> String: return button.text)])
				if correct < 0:
					break
				# Include errors and their repeats, not just a perfect-answer path.
				var mistake: bool = session.turns % 17 == 3
				var selected: int = (correct + 1) % 3 if mistake else correct
				_last_turn = null
				buttons[selected].pressed.emit()
				_check(_last_turn != null and _last_turn.is_correct == (not mistake),
					"Clicking the actual solution is judged correctly: " + session.entry.prompt)
				SB.turn_presented.emit(session.battle_id, session.action_id)
				# Real clicks occur on separate frames. Let the HUD and audio mixer
				# retire each playback instead of queuing a whole campaign in one frame.
				await get_tree().process_frame
			_check(controller.session.state == Constants.BattleState.VICTORY and controller.session.choices_made == 0,
				"Computed math answers finish all packs without inter-wave choices: %s/%d" % [lesson.id, choices])
	controller.queue_free()
	await get_tree().process_frame
	AM.shutdown()
	# The synchronous solver can occupy a whole long frame. Create the grace
	# timer on the next frame so that old delta cannot expire it immediately.
	await get_tree().process_frame
	await get_tree().create_timer(0.1, true, false, true).timeout
	print("Math tests: %d authored questions, %d checks, %d failures" % [_questions, _checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _test_deck(deck: LearningDeck) -> void:
	_check(deck.validate(3).is_empty(), "Math deck validates: " + deck.id)
	for question: LearningEntry in deck.question_entries():
		_questions += 1
		var expected: String = _expected(question.prompt)
		_check(not expected.is_empty() and question.answer == expected,
			"Authored answer matches independent solution: %s = %s (stored %s)" % [question.prompt, expected, question.answer])
		for seed_value: int in 64:
			var rng: RandomNumberGenerator = RandomNumberGenerator.new()
			rng.seed = seed_value
			var sampler: QuestionSampler = QuestionSampler.new(deck, rng)
			var options: Array[LearningEntry] = sampler.answer_options(question)
			var answers: Array[String] = []
			for option: LearningEntry in options:
				if option != null:
					answers.append(option.answer)
			_check(answers.size() == 3 and answers.count(expected) == 1
				and answers[0] != answers[1] and answers[0] != answers[2] and answers[1] != answers[2],
				"Three unique options include the computed solution: %s; %s; seed %d" % [question.prompt, answers, seed_value])


func _expected(prompt: String) -> String:
	if NUMBER_WORDS.has(prompt):
		return NUMBER_WORDS[prompt]
	var source: String = WORD_PROBLEMS.get(prompt, "")
	if _arithmetic.search(prompt) != null:
		source = prompt.replace("×", "*").replace("−", "-")
	if source.is_empty():
		return ""
	var expression: Expression = Expression.new()
	if expression.parse(source) != OK:
		return ""
	return str(expression.execute())


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
