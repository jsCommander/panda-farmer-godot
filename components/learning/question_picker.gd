class_name QuestionPicker extends RefCounted

class Result extends RefCounted:
	# --- State ---

	var question: LearningQuestion
	var options: Array[String] = []
	var correct_slot: int = -1
	var topic: LearningTopic

# --- State ---

var _questions: Array[LearningQuestion] = []
var _source_topics: Dictionary[LearningQuestion, LearningTopic] = {}
var _random_questions: bool = false
var _rng: RandomNumberGenerator
var _progress: Dictionary[String, QuestionProgress] = {}
var _topic_last_practiced_at: Dictionary[String, int] = {}
var _presented: Dictionary[String, bool] = {}
var _previous_id: String = ""
var _current_question: LearningQuestion
var _question_answered: bool = false

# --- Lifecycle ---

func _init(pool: Dictionary[LearningQuestion, LearningTopic], progress: Dictionary = {}, random_questions: bool = false,
		rng: RandomNumberGenerator = null) -> void:
	_questions.assign(pool.keys())
	_source_topics = pool.duplicate()
	_random_questions = random_questions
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
	var selected: LearningQuestion = _next_current()
	_current_question = selected
	_question_answered = false
	if selected == null:
		return null
	_presented[selected.id] = true
	_previous_id = selected.id
	var result: Result = Result.new()
	result.question = selected
	result.topic = _source_topics[selected]
	result.options = _answer_options(selected, result.topic)
	result.correct_slot = result.options.find(selected.correct_answer)
	return result


func record_answer(is_correct: bool, answer_revealed: bool, checked_at: int = -1) -> void:
	assert(_current_question != null, "QuestionPicker: get a question before recording its answer.")
	var now: int = int(Time.get_unix_time_from_system()) if checked_at < 0 else checked_at
	_topic_last_practiced_at[_source_topics[_current_question].id] = clampi(now, 0, QuestionProgress.MAX_TIMESTAMP)
	if not answer_revealed and not _question_answered:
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
	if distractors.size() < 2:
		return []
	distractors.assign(LearningUtils.shuffled_copy(distractors, _rng))
	var result: Array[String] = [question.correct_answer, distractors[0], distractors[1]]
	result.assign(LearningUtils.shuffled_copy(result, _rng))
	return result


func _next_current() -> LearningQuestion:
	var candidates: Array[LearningQuestion] = []
	if not _random_questions:
		for question: LearningQuestion in _questions:
			var progress: QuestionProgress = _progress.get(question.id)
			if (progress == null or progress.shown_count == 0) and not _presented.has(question.id):
				candidates.append(question)
	if candidates.is_empty():
		candidates.assign(_questions)
	if candidates.size() > 1:
		candidates = candidates.filter(func(question: LearningQuestion) -> bool: return question.id != _previous_id)
	if candidates.is_empty():
		return null
	if _random_questions:
		return candidates[_rng.randi_range(0, candidates.size() - 1)]
	var least_shown: Dictionary[float, int] = {}
	for question: LearningQuestion in candidates:
		var weight: float = _weight(question)
		var shown: int = _shown_count(question)
		least_shown[weight] = mini(least_shown.get(weight, shown), shown)
	var eligible: Array[LearningQuestion] = []
	var total_weight: float = 0.0
	for question: LearningQuestion in candidates:
		var weight: float = _weight(question)
		if _shown_count(question) == least_shown[weight]:
			eligible.append(question)
			total_weight += weight
	var roll: float = _rng.randf() * total_weight
	for question: LearningQuestion in eligible:
		roll -= _weight(question)
		if roll <= 0.0:
			return question
	return eligible.back()


func _weight(question: LearningQuestion) -> float:
	var progress: QuestionProgress = _progress.get(question.id)
	return maxf(1.0, 100.0 - progress.accuracy_percent()) if progress != null else 100.0


func _shown_count(question: LearningQuestion) -> int:
	var progress: QuestionProgress = _progress.get(question.id)
	return progress.shown_count if progress != null else 0
