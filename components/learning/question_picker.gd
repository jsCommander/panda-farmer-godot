class_name QuestionPicker extends RefCounted

class Result extends RefCounted:
	# --- State ---

	var question: LearningQuestion
	var options: Array[String] = []
	var correct_slot: int = -1
	var topic: LearningTopic

class Word extends RefCounted:
	# --- State ---

	var variants: Array[LearningQuestion] = []
	var shown: int = 0
	var correct: int = 0
	var last: int = -1

	# --- Public ---

	func learned() -> bool:
		return shown >= Constants.LEARNING_CONFIDENT_MIN_ANSWERS and 100.0 * correct >= shown * Constants.LEARNING_CONFIDENT_ACCURACY

# --- Constants ---

const BLOCK_SIZE: int = 8
const REVIEW_INTERVAL: int = 5

# --- State ---

var words: Array[Word] = []
var completed_blocks: int = 0
var _attempts: int = 0
var _previous: Word
var _round: Array[Word] = []
var _source_topics: Dictionary[LearningQuestion, LearningTopic] = {}
var _rng: RandomNumberGenerator
var _progress: Dictionary[String, QuestionProgress] = {}
var _topic_last_practiced_at: Dictionary[String, int] = {}
var _current_question: LearningQuestion
var _question_answered: bool = false

# --- Lifecycle ---

func _init(pool: Dictionary[LearningQuestion, LearningTopic], progress: Dictionary = {}, _whole_pool_batch: bool = false,
		rng: RandomNumberGenerator = null) -> void:
	_source_topics = pool.duplicate()
	_rng = rng
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
	var questions: Dictionary[String, QuestionProgress] = {}
	questions.assign(progress.get("question_progress", {}))
	for question_id: String in questions:
		_progress[question_id] = questions[question_id].copy()
	var by_answer: Dictionary[String, Word] = {}
	for question: LearningQuestion in pool:
		var key: String = question.correct_answer.strip_edges().to_lower()
		if not by_answer.has(key):
			by_answer[key] = Word.new()
			words.append(by_answer[key])
		var word: Word = by_answer[key]
		word.variants.append(question)
		var history: QuestionProgress = _progress.get(question.id)
		if history != null and history.shown_count > 0:
			_attempts += history.shown_count
			word.shown += history.shown_count
			word.correct += history.correct_count
			word.last = maxi(word.last, history.last_checked_at)
			if _previous == null or word.last > _previous.last:
				_previous = word
	completed_blocks = mini(progress.get("completed_blocks", 0), block_count())
	_advance()
	_topic_last_practiced_at.assign(progress.get("topic_last_practiced_at", {}))

# --- Public ---

func block_count() -> int:
	return ceili(float(words.size()) / BLOCK_SIZE)


func current_words() -> Array[Word]:
	return block_words(completed_blocks)


func block_words(index: int) -> Array[Word]:
	return words.slice(index * BLOCK_SIZE, (index + 1) * BLOCK_SIZE)


func get_next_question() -> Result:
	if words.is_empty():
		return null
	var selected: LearningQuestion = _select_variant(_next_word())
	_current_question = selected
	_question_answered = false
	var result: Result = Result.new()
	result.question = selected
	result.topic = _source_topics[selected]
	result.options = _answer_options(selected, result.topic)
	result.correct_slot = result.options.find(selected.correct_answer)
	return result


func record_answer(is_correct: bool, checked_at: int = -1) -> void:
	assert(_current_question != null, "QuestionPicker: get a question before recording its answer.")
	var now: int = int(Time.get_unix_time_from_system()) if checked_at < 0 else checked_at
	_topic_last_practiced_at[_source_topics[_current_question].id] = clampi(now, 0, QuestionProgress.MAX_TIMESTAMP)
	if not _question_answered:
		var question_id: String = _current_question.id
		if not _progress.has(question_id):
			_progress[question_id] = QuestionProgress.new()
		_progress[question_id].record(is_correct, now)
		_attempts += 1
		_previous.shown += 1
		_previous.correct += int(is_correct)
		_previous.last = now
		_question_answered = true
		_advance()


func get_progress() -> Dictionary:
	var questions: Dictionary[String, QuestionProgress] = {}
	for question_id: String in _progress:
		questions[question_id] = _progress[question_id].copy()
	return {"question_progress": questions, "topic_last_practiced_at": _topic_last_practiced_at.duplicate(),
		"completed_blocks": completed_blocks}

# --- Private ---

func _answer_options(question: LearningQuestion, source: LearningTopic) -> Array[String]:
	var distractors: Array[String] = []
	var answers: Dictionary[String, bool] = {question.correct_answer.strip_edges().to_lower(): true}
	for candidate: LearningQuestion in source.questions:
		var key: String = candidate.correct_answer.strip_edges().to_lower()
		if not answers.has(key):
			answers[key] = true
			distractors.append(candidate.correct_answer)
	distractors.assign(LearningUtils.shuffled_copy(distractors, _rng))
	var result: Array[String] = [question.correct_answer, distractors[0], distractors[1]]
	result.assign(LearningUtils.shuffled_copy(result, _rng))
	return result


func _advance() -> void:
	while completed_blocks < block_count():
		for word: Word in current_words():
			if not word.learned():
				return
		completed_blocks += 1
		_round.clear()


func _next_word() -> Word:
	var finished: bool = completed_blocks == block_count()
	if finished or (completed_blocks > 0 and (_attempts + 1) % REVIEW_INTERVAL == 0 and _previous in current_words()):
		return _review(mini(words.size(), completed_blocks * BLOCK_SIZE))
	if _round.is_empty():
		for word: Word in current_words():
			if not word.learned():
				_round.append(word)
		_round.assign(LearningUtils.shuffled_copy(_round, _rng))
	if _round.back() == _previous:
		if _round.size() > 1:
			return _round.pop_front()
		if words.size() > 1:
			return _review(mini(words.size(), (completed_blocks + 1) * BLOCK_SIZE))
	return _round.pop_back()


func _review(limit: int) -> Word:
	var oldest: Word
	for index: int in limit:
		var word: Word = words[index]
		if word == _previous and limit > 1:
			continue
		if oldest == null or word.last < oldest.last or (word.last == oldest.last and word.shown < oldest.shown):
			oldest = word
	return oldest


func _select_variant(word: Word) -> LearningQuestion:
	_previous = word
	return word.variants[word.shown % word.variants.size()]
