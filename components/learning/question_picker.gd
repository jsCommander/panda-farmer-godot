class_name QuestionPicker extends RefCounted

class Result extends RefCounted:
	# --- State ---

	var question: LearningQuestion
	var options: Array[String] = []
	var correct_slot: int = -1
	var topic: LearningTopic

# --- Constants ---

const LESSON_BATCH_SIZE: int = 3

# --- State ---

var _questions: Array[LearningQuestion] = []
var _batch: Array[LearningQuestion] = []
var _remaining: Array[LearningQuestion] = []
var _source_topics: Dictionary[LearningQuestion, LearningTopic] = {}
var _batch_size: int
var _rng: RandomNumberGenerator
var _progress: Dictionary[String, QuestionProgress] = {}
var _topic_last_practiced_at: Dictionary[String, int] = {}
var _previous_id: String = ""
var _current_question: LearningQuestion
var _question_answered: bool = false

# --- Lifecycle ---

func _init(pool: Dictionary[LearningQuestion, LearningTopic], progress: Dictionary = {}, whole_pool_batch: bool = false,
		rng: RandomNumberGenerator = null) -> void:
	_questions.assign(pool.keys())
	_source_topics = pool.duplicate()
	_batch_size = _questions.size() if whole_pool_batch else LESSON_BATCH_SIZE
	_rng = rng
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
	var questions: Dictionary[String, QuestionProgress] = {}
	questions.assign(progress.get("question_progress", {}))
	for question_id: String in questions:
		_progress[question_id] = questions[question_id].copy()
	_topic_last_practiced_at.assign(progress.get("topic_last_practiced_at", {}))

# --- Public ---

func get_next_question() -> Result:
	if _questions.is_empty():
		return null
	if _batch.is_empty():
		_fill_batch()
	var selected: LearningQuestion = _batch.pop_front()
	_current_question = selected
	_question_answered = false
	_previous_id = selected.id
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
		_question_answered = true


func get_progress() -> Dictionary:
	var questions: Dictionary[String, QuestionProgress] = {}
	for question_id: String in _progress:
		questions[question_id] = _progress[question_id].copy()
	return {"question_progress": questions, "topic_last_practiced_at": _topic_last_practiced_at.duplicate()}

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


func _fill_batch() -> void:
	if _remaining.is_empty():
		_remaining.assign(LearningUtils.shuffled_copy(_questions, _rng))
		if _remaining.size() > 1 and _remaining[0].id == _previous_id:
			var other: int = _rng.randi_range(1, _remaining.size() - 1)
			var first: LearningQuestion = _remaining[0]
			_remaining[0] = _remaining[other]
			_remaining[other] = first
	for index: int in mini(_batch_size, _remaining.size()):
		_batch.append(_remaining.pop_front())
