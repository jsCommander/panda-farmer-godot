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
	await tests.describe("Learning calculations", func() -> void:
		await tests.it("computes accuracy and practice dates from unique question history", func() -> void:
			var history: QuestionProgress = _history(10, 8, 100)
			tests.check(history.accuracy_percent() == 80.0 and LearningText.accuracy(10, 8) == "80% · 8 из 10",
				"Eight correct answers out of ten show eighty percent with their full history")
			tests.check(LearningText.accuracy(0, 0) == "Нет ответов" and LearningText.accuracy(1, 1) == "100% · 1 из 1",
				"No answers differ from one correct answer; neither creates a mastered flag")
			var topic: LearningTopic = _topic("fruit", ["apple", "pear", "plum"])
			topic.questions.append(topic.questions[0])
			var progress: Dictionary[String, QuestionProgress] = {"apple": history, "pear": _history(1, 0, 90)}
			tests.check(LearningText.topic_summary(topic, progress, 100, 100 + 8 * 86400, 7 * 86400)
				== "Правильность: 73% · 8 из 11\nПоследнее занятие: 8 дней назад\nПора повторить",
				"Topic totals sum unique questions, not averages of percentages or duplicate IDs")
			tests.check(LearningText.topic_columns(topic, progress) == {"answers": "8 из 11 (73%)", "questions": "3", "status": "В процессе"}
				and LearningText.topic_columns(topic, {}) == {"answers": "—", "questions": "3", "status": "В процессе"},
				"Topic columns show the unique question count and correct answers with their percentage in one cell")
			tests.check(LearningText.topic_columns(topic, {"apple": _history(1, 0, 100)})
				== {"answers": "0 из 1 (0%)", "questions": "3", "status": "В процессе"},
				"A failed answer has zero accuracy, unlike the dash for a topic without answers")
			tests.check(not history.is_due(99, 10) and not history.is_due(109, 10) and history.is_due(110, 10),
				"Review starts at the exact interval, never for a future check")
			tests.check(LearningText.last_practice(0, 999) == "ещё не было"
				and LearningText.last_practice(100, 100) == "сегодня"
				and LearningText.last_practice(100, 100 + 21 * 86400) == "21 день назад",
				"Practice dates distinguish never, today and whole days")
		)

		await tests.it("requires reinforcement of every question before marking a topic learned", func() -> void:
			var topic: LearningTopic = _topic("fruit", ["apple", "pear", "plum"])
			var progress: Dictionary[String, QuestionProgress] = {"apple": _history(100, 100, 100)}
			var columns: Dictionary[String, String] = LearningText.topic_columns(topic, progress)
			tests.check(columns.questions == "3" and columns.answers == "100 из 100 (100%)" and columns.status == "В процессе",
				"Repeated answers increase the answer count, not the number of questions or the whole topic's status")
			progress = {"apple": _history(1, 1, 100), "pear": _history(1, 1, 100), "plum": _history(1, 1, 100)}
			columns = LearningText.topic_columns(topic, progress)
			tests.check(columns.questions == "3" and columns.answers == "3 из 3 (100%)" and columns.status == "В процессе",
				"Answering each question correctly once covers the topic without claiming reinforcement")
			progress = {"apple": _history(5, 4, 100), "pear": _history(3, 3, 100), "plum": _history(3, 3, 100)}
			columns = LearningText.topic_columns(topic, progress)
			tests.check(columns.status == "Выучено" and columns.questions == "3" and columns.answers == "10 из 11 (91%)",
				"Every question needs at least three checks and eighty percent accuracy to be well reinforced")
			progress["apple"] = _history(3, 2, 100)
			columns = LearningText.topic_columns(topic, progress)
			tests.check(columns.status == "В процессе" and columns.answers == "8 из 9 (89%)",
				"A high topic average cannot conceal a weak individual question")
			progress["apple"] = _history(0, 0, 100)
			columns = LearningText.topic_columns(topic, progress)
			tests.check(columns.questions == "3" and columns.answers == "6 из 6 (100%)" and columns.status == "В процессе",
				"A zero-answer record does not add an answer or change the authored question count")
			tests.check(LearningText.topic_columns(_topic("empty", []), {}).status == "В процессе",
				"An empty topic remains in progress and never acquires a reinforced status")
		)

		await tests.it("builds ordinary and boss pools from the assigned topics", func() -> void:
			var fruit: LearningTopic = _topic("fruit", ["apple", "pear", "plum"])
			var food: LearningTopic = _topic("food", ["pear", "bread", "milk"])
			var sea: LearningTopic = _topic("sea", ["fish", "crab", "whale"])
			var forest: ZoneData = _zone("forest", [fruit, food, fruit])
			var ocean: ZoneData = _zone("ocean", [sea])
			var campaign: CampaignData = CampaignData.new()
			campaign.zones = [forest, ocean]
			var ordinary: Dictionary[LearningQuestion, LearningTopic] = campaign.learning_questions(forest.levels[0])
			tests.check(ordinary.size() == 3 and ordinary.keys() == fruit.questions
				and ordinary.values().all(func(source: LearningTopic) -> bool: return source == fruit),
				"An ordinary level's prepared pool contains only its assigned topic and retains each source")
			var boss: CampaignLevelData = forest.levels.back()
			var mixed: Dictionary[LearningQuestion, LearningTopic] = campaign.learning_questions(boss)
			var ids: PackedStringArray = []
			for question: LearningQuestion in mixed:
				ids.append(question.id)
			tests.check(boss.topic == null and ids == PackedStringArray(["apple", "pear", "plum", "bread", "milk"])
				and mixed[fruit.questions[1]] == fruit,
				"A boss pool combines its zone's ordinary lessons, removes repeated question IDs and needs no boss topic")
			tests.check(not mixed.has(sea.questions[0]) and not mixed.has(food.questions[0]),
				"The builder excludes foreign-zone questions and repeated copies of a shared question")
			campaign.visited_zone_ids = ["forest", "ocean"]
			campaign.level_ratings[forest.levels[0].id] = Constants.LevelState.GOLD
			campaign.level_ratings[boss.id] = Constants.LevelState.GOLD
			tests.check(campaign.learning_questions(forest.levels[0]) == ordinary
				and campaign.learning_questions(boss) == mixed,
				"Stars and visits never replace either an assigned lesson or a boss's zone pool")
			var restored: CampaignData = campaign.create_state()
			tests.check(restored.learning_questions(boss) == mixed,
				"A campaign state copy rebuilds the same pool from content without a saved topic selection")
			var missing: CampaignLevelData = CampaignLevelData.new()
			missing.id = "missing_boss"
			missing.is_boss = true
			tests.check(campaign.learning_questions(null).is_empty() and campaign.learning_questions(missing).is_empty(),
				"Missing level or boss-zone context exposes no question pool")
			mixed.clear()
			tests.check(campaign.learning_questions(boss).size() == 5 and fruit.questions.size() == 3,
				"A returned runtime pool can be changed without mutating the authored topic resources")
		)

		await tests.it("shares history by stable question ID", func() -> void:
			var first_topic: LearningTopic = _topic("fruit", ["apple", "pear", "plum"])
			var second_topic: LearningTopic = _topic("food", ["pear", "plum", "apple"])
			var player: PlayerData = PlayerData.new()
			player.question_progress = {"pear": _history(10, 10, 50), "plum": _history(10, 10, 50)}
			var first: QuestionPicker = QuestionPicker.new(_pool(first_topic), player.learning_snapshot(), false, _rng())
			tests.check(first.get_next_question().question.id == "apple", "The first topic offers its untested apple question")
			first.record_answer(true, false, 100)
			tests.check(not player.question_progress.has("apple") and player.topic_last_practiced_at.is_empty(),
				"The picker owns the only changing history until its result is applied")
			player.set_learning_progress(first.get_progress())
			var second: QuestionPicker = QuestionPicker.new(_pool(second_topic), player.learning_snapshot(), false, _rng())
			tests.check(second.get_next_question().question.id == "apple", "The second topic prefers the shared question with fewer answers")
			second.record_answer(false, false, 200)
			player.set_learning_progress(second.get_progress())
			tests.check(first_topic.questions[0] != second_topic.questions[2]
				and player.question_progress.size() == 3 and player.question_progress["apple"].shown_count == 2
				and player.question_progress["apple"].correct_count == 1
				and player.question_progress["apple"].last_checked_at == 200,
				"Distinct embedded questions with the same ID update one shared history")
			tests.check(player.topic_last_practiced_at == {"fruit": 100, "food": 200},
				"Each accepted answer records the practice date of its source topic")
			second.record_answer(true, false, 300)
			player.set_learning_progress(second.get_progress())
			tests.check(player.question_progress["apple"].shown_count == 2
				and player.question_progress["apple"].correct_count == 1
				and player.question_progress["apple"].last_checked_at == 200
				and player.topic_last_practiced_at["food"] == 300,
				"Retrying the current question is practice, not another knowledge check")
			var returned: Dictionary = second.get_progress()
			returned.question_progress["apple"].record(true, 400)
			returned.topic_last_practiced_at["food"] = 400
			tests.check(second.get_progress().question_progress["apple"].shown_count == 2
				and player.question_progress["apple"].shown_count == 2
				and second.get_progress().topic_last_practiced_at["food"] == 300
				and player.topic_last_practiced_at["food"] == 300,
				"Returned progress snapshots do not share mutable counters or dates with the picker or player")
		)

		await tests.it("does not count a revealed correction as a new check", func() -> void:
			var topic: LearningTopic = _topic("fruit", ["apple", "pear", "plum"])
			var picker: QuestionPicker = QuestionPicker.new(_pool(topic), {}, false, _rng())
			var hinted: String = picker.get_next_question().question.id
			picker.record_answer(true, true, 100)
			picker.record_answer(false, false, 200)
			tests.check(not picker.get_progress().question_progress.has(hinted)
				and picker.get_progress().topic_last_practiced_at["fruit"] == 200,
				"An answer revealed by a hint marks practice but neither it nor a later click becomes a knowledge check")
			var missed: String = picker.get_next_question().question.id
			picker.record_answer(false, false, 300)
			picker.record_answer(true, false, 400)
			var history: QuestionProgress = picker.get_progress().question_progress[missed]
			tests.check(history.shown_count == 1 and history.correct_count == 0 and history.last_checked_at == 300,
				"Retrying after a mistake preserves exactly one failed check without requiring the reveal flag")
			var correct: String = picker.get_next_question().question.id
			picker.record_answer(true, false, 500)
			picker.record_answer(true, false, 600)
			history = picker.get_progress().question_progress[correct]
			tests.check(history.shown_count == 1 and history.correct_count == 1 and history.last_checked_at == 500,
				"The picker records the first unrevealed answer once, even if called again without the reveal flag")
		)

		await tests.it("reports invalid authored topic contracts", func() -> void:
			var topic: LearningTopic = _topic("fruit", ["apple", "pear", "plum"])
			tests.check(topic.validate().is_empty(), "A topic with three unambiguous questions is valid")
			topic.description = " "
			tests.check(not topic.validate().is_empty(), "A topic needs a meaningful description separately from its question instruction")
			topic.description = "Practice fruit names."
			topic.tags.clear()
			tests.check(not topic.validate().is_empty(), "A topic must declare tags from the allowed set")
			topic.tags = [Constants.LearningTag.ENGLISH, Constants.LearningTag.ENGLISH]
			tests.check(not topic.validate().is_empty(), "Duplicate topic tags are rejected rather than producing repeated badges")
			topic.tags = [999 as Constants.LearningTag]
			tests.check(not topic.validate().is_empty(), "A tag outside the enum is rejected even when authored directly in a resource file")
			topic.tags = [Constants.LearningTag.ENGLISH, Constants.LearningTag.NOUNS]
			var repeated: LearningQuestion = LearningQuestion.new()
			repeated.id = "another_apple"
			repeated.text = "A different question about an apple"
			repeated.correct_answer = "apple"
			topic.questions.append(repeated)
			tests.check(topic.validate().is_empty(), "Different questions may share a correct answer when three distinct answer choices remain")
			repeated.text = topic.questions[0].text
			tests.check(not topic.validate().is_empty(), "Repeated question text remains invalid even with a different ID")
			repeated.text = "A different question about an apple"
			repeated.id = topic.questions[0].id
			tests.check(not topic.validate().is_empty(), "Repeated question IDs remain invalid even with different text")
			repeated.id = "another_apple"
			topic.questions[2].correct_answer = " APPLE "
			tests.check(not topic.validate().is_empty(), "Two distinct normalized answers cannot supply three different answer choices")
			topic.questions[2].correct_answer = "plum"
			topic.questions[2].id = ""
			tests.check(not topic.validate().is_empty(), "Authored questions must have an explicit permanent ID")
		)

		await tests.it("uses the intended prompt language for contextual questions", func() -> void:
			var topic: LearningTopic = _topic("fruit_context", ["apple", "pear", "plum"])
			topic.tags = [Constants.LearningTag.ENGLISH, Constants.LearningTag.WORDS_IN_CONTEXT]
			topic.instruction = "Заполни пропуск английским словом"
			topic.questions[0].text = "На яблоне созрело красное ___."
			topic.questions[1].text = "На грушевом дереве созрела ___."
			topic.questions[2].text = "Чернослив делают из ___."
			tests.check(topic.validate().is_empty(), "Russian context prompts accept English answer options")
			topic.questions[0].text = "A red ___ grows on the tree."
			tests.check(topic.validate() == PackedStringArray([
				"Context question apple must use a Russian prompt; English belongs in the answer options."]),
				"An English context sentence is rejected with the question ID at the content boundary")
			topic.questions[0].text = "A red ___ grows on the tree. Выбери фрукт."
			tests.check(not topic.validate().is_empty(),
				"A Russian hint does not make an English context sentence suitable for a Russian-speaking learner")
		)

		await tests.it("uses the intended answer language", func() -> void:
			var question: LearningQuestion = LearningQuestion.new()
			question.id = "quiz_bird"
			question.text = "Кто вьёт гнездо?"
			question.correct_answer = "A bird"
			tests.check(question.validate().is_empty(), "A Russian quiz question accepts an English answer")
			question.correct_answer = "Птица"
			tests.check(question.validate() == PackedStringArray([
				"Question quiz_bird must use an English or numeric answer, not Russian."]),
				"A Russian quiz answer is rejected with its permanent question ID")
			question.correct_answer = "A bird (птица)"
			tests.check(not question.validate().is_empty(), "A Russian translation cannot leak into an English answer option")
			question.text = "Сколько будет 7 × 9?"
			question.correct_answer = "63"
			tests.check(question.validate().is_empty(), "Numeric math answers remain valid")
		)

		await tests.it("rejects answer essays but accepts complete phrases of up to three words", func() -> void:
			var question: LearningQuestion = LearningQuestion.new()
			question.id = "short_answer"
			question.text = "Какой бассейн выбрать?"
			for answer: String in ["Yes", "A lifeguard", "The open pool", "Earth's natural satellite", "Don't touch samples."]:
				question.correct_answer = answer
				tests.check(question.validate().is_empty(), "A complete answer of up to three words is valid: " + answer)
			question.correct_answer = "In the open pool"
			tests.check(question.validate() == PackedStringArray([
				"Question short_answer answer must contain at most 3 words (4): In the open pool"]),
				"A fourth word is rejected with the question ID and offending answer")
			question.correct_answer = "In the open pool with a lifeguard"
			tests.check(not question.validate().is_empty(), "Safety explanations belong in the prompt rather than a seven-word answer")
			question.correct_answer = "In\tthe\nopen\rpool"
			tests.check(not question.validate().is_empty(), "Tabs and line breaks cannot bypass the answer word limit")
			question.correct_answer = "  The   open   pool  "
			tests.check(question.validate().is_empty(), "Incidental surrounding or repeated spaces do not count as extra words")
		)

		await tests.it("formats topic tags independently of question selection", func() -> void:
			var topic: LearningTopic = _topic("fruit", ["apple", "pear", "plum"])
			var selectable: bool = false
			for property: Dictionary in topic.get_property_list():
				if property.name == "tags":
					var choices: String = property.hint_string
					selectable = property.type == TYPE_ARRAY and choices.contains("English:0") \
						and choices.contains("Nouns:1") and choices.contains("Adjectives:2") and choices.contains("Math:5")
			tests.check(selectable, "The resource inspector offers named enum choices for each topic tag, not a free-form text field")
			tests.check(LearningText.tag_name(Constants.LearningTag.ENGLISH) == "Английский"
				and LearningText.tag_name(Constants.LearningTag.NOUNS) == "Существительные"
				and LearningText.tag_name(Constants.LearningTag.ADJECTIVES) == "Прилагательные"
				and LearningText.tag_name(Constants.LearningTag.VERBS) == "Глаголы",
				"English topic badges use shared names from the fixed tag enum")
			tests.check(LearningText.tag_name(Constants.LearningTag.WORDS_IN_CONTEXT) == "Слова в контексте"
				and LearningText.tag_name(Constants.LearningTag.MATH) == "Математика"
				and LearningText.tag_name(Constants.LearningTag.COUNTING) == "Счёт"
				and LearningText.tag_name(Constants.LearningTag.WORLD) == "Окружающий мир"
				and LearningText.tag_name(Constants.LearningTag.QUIZ) == "Викторина"
				and LearningText.tag_name(Constants.LearningTag.REVIEW) == "Повторение",
				"Context, arithmetic, quiz and review topics use the same fixed tag set")
		)

	)
	await tests.describe("Question selection", func() -> void:
		await tests.it("offers unseen questions before repeated practice", func() -> void:
			var topic: LearningTopic = _topic("fruit", ["apple", "pear", "plum"])
			var progress: Dictionary[String, QuestionProgress] = {"apple": _history(10, 0, 100)}
			var picker: QuestionPicker = QuestionPicker.new(_pool(topic), {"question_progress": progress}, false, _rng())
			var first: LearningQuestion = picker.get_next_question().question
			picker.record_answer(true, false, 101)
			var second: LearningQuestion = picker.get_next_question().question
			tests.check(first.id != "apple" and second.id != "apple" and second != first,
				"Both unseen questions are offered before a previously missed question")
			tests.check(progress.size() == 1 and progress["apple"].shown_count == 10,
				"Question selection and local answers do not mutate player-owned progress")
			var previous: String = second.id
			var repeated: bool = false
			for index: int in 200:
				var question: LearningQuestion = picker.get_next_question().question
				repeated = repeated or question.id == previous
				picker.record_answer(true, false, 102 + index)
				previous = question.id
			tests.check(not repeated, "A question never immediately repeats while another is available")
		)

		await tests.it("weights practice toward questions needing reinforcement", func() -> void:
			var topic: LearningTopic = _topic("fruit", ["weak", "confident", "perfect"])
			var progress: Dictionary[String, QuestionProgress] = {
				"weak": _history(10, 2, 100), "confident": _history(10, 8, 100), "perfect": _history(10, 10, 100)}
			var weak: int = 0
			var perfect: int = 0
			var rng: RandomNumberGenerator = _rng()
			for sample: int in 5000:
				var picker: QuestionPicker = QuestionPicker.new(_pool(topic), {"question_progress": progress}, false, rng)
				var question: LearningQuestion = picker.get_next_question().question
				weak += int(question.id == "weak")
				perfect += int(question.id == "perfect")
			tests.check(weak > 3800 and weak < 4150 and perfect > 15 and perfect < 90,
				"Weights 80, 20 and 1 favor mistakes and still allow a perfect question to return")
			progress = {"weak": _history(10, 8, 100), "confident": _history(5, 4, 100), "perfect": _history(20, 16, 100)}
			var tied: QuestionPicker = QuestionPicker.new(_pool(topic), {"question_progress": progress}, false, _rng())
			tests.check(tied.get_next_question().question.id == "confident", "Equal percentages favor the question with fewer answered appearances")
		)

		await tests.it("mixes boss questions and builds their options", func() -> void:
			var current: LearningTopic = _topic("fruit", ["apple", "pear", "plum"])
			var old: LearningTopic = _topic("animals", ["cat", "dog", "fox", "unseen"])
			var progress: Dictionary[String, QuestionProgress] = {"cat": _history(2, 1, 10), "dog": _history(1, 1, 20),
				"fox": _history(1, 0, 995)}
			var campaign: CampaignData = CampaignData.new()
			var zone: ZoneData = _zone("forest", [current, old])
			campaign.zones = [zone]
			var pool: Dictionary[LearningQuestion, LearningTopic] = campaign.learning_questions(zone.levels.back())
			var picker: QuestionPicker = QuestionPicker.new(pool, {"question_progress": progress}, true, _rng())
			pool.clear()
			var seen: Dictionary[String, bool] = {}
			var previous: String = ""
			var valid: bool = true
			for index: int in 200:
				var result: QuestionPicker.Result = picker.get_next_question()
				seen[result.question.id] = true
				valid = valid and result.question.id != previous and result.topic.questions.has(result.question)
				var options: Array[String] = result.options
				valid = valid and options.size() == 3 and options[result.correct_slot] == result.question.correct_answer \
					and options[0] != options[1] and options[0] != options[2] and options[1] != options[2]
				for option: String in options:
					valid = valid and result.topic.questions.any(func(question: LearningQuestion) -> bool:
						return question.correct_answer == option)
				picker.record_answer(true, false, 1000 + index)
				previous = result.question.id
			tests.check(valid and seen.size() == 7,
				"Random boss questions cover both supplied topics, never immediately repeat and keep source-topic answer options")
			tests.check(progress["cat"].shown_count == 2 and not progress.has("unseen")
				and picker.get_progress().topic_last_practiced_at.has("fruit")
				and picker.get_progress().topic_last_practiced_at.has("animals"),
				"A boss updates only local shared history and practice dates for the actual source topics")
			var ordinary: QuestionPicker = QuestionPicker.new(_pool(current), {"question_progress": progress}, false, _rng())
			var confined: bool = true
			for index: int in 20:
				var result: QuestionPicker.Result = ordinary.get_next_question()
				confined = confined and result.topic == current and current.questions.has(result.question)
				ordinary.record_answer(true, false, 2000 + index)
			tests.check(confined, "Old foreign-topic history never injects a fifth-question review into an ordinary level")
		)

		await tests.it("places the correct answer in any option slot", func() -> void:
			var picker: QuestionPicker = QuestionPicker.new(_pool(_topic("fruit", ["apple", "pear", "plum", "cherry"])), {}, false, _rng())
			var slots: Dictionary[int, bool] = {}
			var valid: bool = true
			var first: QuestionPicker.Result = picker.get_next_question()
			var original_options: Array[String] = first.options.duplicate()
			for index: int in 60:
				var result: QuestionPicker.Result = picker.get_next_question()
				valid = valid and result.options.size() == 3 and result.correct_slot >= 0 and result.correct_slot < 3
				if valid:
					valid = result.options[result.correct_slot] == result.question.correct_answer \
						and result.options.count(result.question.correct_answer) == 1 \
						and result.options[0] != result.options[1] and result.options[0] != result.options[2] \
						and result.options[1] != result.options[2]
				slots[result.correct_slot] = true
			tests.check(valid and slots.size() == 3, "Answer strings contain exactly one correct answer and its slot follows every shuffle")
			tests.check(first.options == original_options and first.options[first.correct_slot] == first.question.correct_answer,
				"Choosing another question does not change a previously returned question's answer slots")
		)

		await tests.it("keeps numeric answers distinct when math results repeat", func() -> void:
			var topic: LearningTopic = _topic("math", ["sum_five", "difference_five", "sum_four", "sum_six"])
			topic.questions[0].text = "2 + 3"
			topic.questions[0].correct_answer = "5"
			topic.questions[1].text = "7 − 2"
			topic.questions[1].correct_answer = "5"
			topic.questions[2].text = "2 + 2"
			topic.questions[2].correct_answer = "4"
			topic.questions[3].text = "3 + 3"
			topic.questions[3].correct_answer = "6"
			tests.check(topic.validate().is_empty(), "Two arithmetic questions with result five are valid separate learning material")
			var picker: QuestionPicker = QuestionPicker.new(_pool(topic), {}, false, _rng())
			var seen: Dictionary[String, bool] = {}
			var valid: bool = true
			for index: int in 4:
				var result: QuestionPicker.Result = picker.get_next_question()
				valid = valid and not seen.has(result.question.id) and result.options.size() == 3 \
					and result.options.has("4") and result.options.has("5") and result.options.has("6") \
					and result.options[result.correct_slot] == result.question.correct_answer
				seen[result.question.id] = true
				picker.record_answer(result.question.id != "difference_five", false, 100 + index)
			var progress: Dictionary = picker.get_progress().question_progress
			tests.check(valid and seen.size() == 4 and progress.size() == 4,
				"Every unseen example is selected once and its three displayed numeric options stay distinct")
			tests.check(progress.sum_five.shown_count == 1 and progress.sum_five.correct_count == 1
				and progress.difference_five.shown_count == 1 and progress.difference_five.correct_count == 0,
				"Equal results never merge the answer history of different arithmetic question IDs")
		)

		await tests.it("handles empty question lists without inventing answers", func() -> void:
			var empty: LearningTopic = _topic("empty", [])
			var none: QuestionPicker = QuestionPicker.new(_pool(empty), {}, false, _rng())
			tests.check(none.get_next_question() == null,
				"An empty ordinary pool returns no question instead of switching to unrelated material")
			var mixed: QuestionPicker = QuestionPicker.new({}, {}, true, _rng())
			tests.check(mixed.get_next_question() == null, "An empty random pool also returns no question")
		)

	)
	await tests.finish()


func _zone(id: String, topics: Array[LearningTopic]) -> ZoneData:
	var result: ZoneData = ZoneData.new()
	result.id = id
	for index: int in topics.size():
		var level: CampaignLevelData = CampaignLevelData.new()
		level.id = "%s_lesson_%d" % [id, index]
		level.topic = topics[index]
		result.levels.append(level)
	var boss: CampaignLevelData = CampaignLevelData.new()
	boss.id = id + "_boss"
	boss.is_boss = true
	result.levels.append(boss)
	return result


func _pool(topic: LearningTopic) -> Dictionary[LearningQuestion, LearningTopic]:
	var level: CampaignLevelData = CampaignLevelData.new()
	level.topic = topic
	return CampaignData.new().learning_questions(level)


func _topic(id: String, question_ids: Array[String]) -> LearningTopic:
	var result: LearningTopic = LearningTopic.new()
	result.id = id
	result.title = id
	result.tags = [Constants.LearningTag.ENGLISH, Constants.LearningTag.NOUNS]
	result.description = "Practice fruit names."
	result.instruction = "Choose an answer"
	for question_id: String in question_ids:
		var question: LearningQuestion = LearningQuestion.new()
		question.id = question_id
		question.text = "Question " + question_id
		question.correct_answer = question_id
		result.questions.append(question)
	return result


func _history(shown: int, correct: int, checked_at: int) -> QuestionProgress:
	var result: QuestionProgress = QuestionProgress.new()
	result.restore({"shown_count": shown, "correct_count": correct, "last_checked_at": checked_at})
	return result


func _rng() -> RandomNumberGenerator:
	var result: RandomNumberGenerator = RandomNumberGenerator.new()
	result.seed = 1407
	return result
