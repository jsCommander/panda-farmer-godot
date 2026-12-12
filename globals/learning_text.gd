class_name LearningText extends RefCounted

# --- Public ---

static func level_title(level: CampaignLevelData, topic: LearningTopic) -> String:
	return topic.title if topic != null and topic != level.topic else level.display_name


static func tag_name(tag: Constants.LearningTag) -> String:
	match tag:
		Constants.LearningTag.ENGLISH:
			return "Английский"
		Constants.LearningTag.GEORGIAN:
			return "Грузинский"
		Constants.LearningTag.NOUNS:
			return "Существительные"
		Constants.LearningTag.ADJECTIVES:
			return "Прилагательные"
		Constants.LearningTag.VERBS:
			return "Глаголы"
		Constants.LearningTag.WORDS_IN_CONTEXT:
			return "Слова в контексте"
		Constants.LearningTag.READING:
			return "Чтение"
		Constants.LearningTag.MATH:
			return "Математика"
		Constants.LearningTag.COUNTING:
			return "Счёт"
		Constants.LearningTag.WORLD:
			return "Окружающий мир"
		Constants.LearningTag.QUIZ:
			return "Викторина"
		Constants.LearningTag.REVIEW:
			return "Повторение"
	return ""


static func accuracy(shown_count: int, correct_count: int) -> String:
	if shown_count <= 0:
		return "Нет ответов"
	return "%d%% · %d из %d" % [roundi(100.0 * correct_count / shown_count), correct_count, shown_count]


static func topic_columns(topic: LearningTopic, progress: Dictionary[String, QuestionProgress]) -> Dictionary[String, String]:
	var shown: int = 0
	var correct: int = 0
	var seen: Dictionary[String, bool] = {}
	for question: LearningQuestion in topic.questions:
		if seen.has(question.id):
			continue
		seen[question.id] = true
		var history: QuestionProgress = progress.get(question.id)
		if history != null:
			shown += history.shown_count
			correct += history.correct_count
	var status: String = "Выучено" if LearningUtils.is_topic_learned(topic, progress) else "В процессе"
	return {"answers": "%d из %d (%d%%)" % [correct, shown, roundi(100.0 * correct / shown)] if shown > 0 else "—",
		"questions": str(seen.size()), "status": status}


static func topic_summary(topic: LearningTopic, progress: Dictionary[String, QuestionProgress],
		last_practiced_at: int, now: int, review_after_seconds: int) -> String:
	var shown: int = 0
	var correct: int = 0
	var due: bool = false
	var seen: Dictionary[String, bool] = {}
	for question: LearningQuestion in topic.questions:
		if seen.has(question.id):
			continue
		seen[question.id] = true
		var history: QuestionProgress = progress.get(question.id)
		if history == null:
			continue
		shown += history.shown_count
		correct += history.correct_count
		due = due or history.is_due(now, review_after_seconds)
	var result: String = "Правильность: " + accuracy(shown, correct)
	result += "\nПоследнее занятие: " + last_practice(last_practiced_at, now)
	if due:
		result += "\nПора повторить"
	return result


static func last_practice(last_practiced_at: int, now: int) -> String:
	if last_practiced_at <= 0:
		return "ещё не было"
	var days: int = floori(float(maxi(0, now - last_practiced_at)) / Constants.SECONDS_PER_DAY)
	if days == 0:
		return "сегодня"
	var suffix: String = "дней"
	if days % 100 < 11 or days % 100 > 14:
		if days % 10 == 1:
			suffix = "день"
		elif days % 10 in [2, 3, 4]:
			suffix = "дня"
	return "%d %s назад" % [days, suffix]
