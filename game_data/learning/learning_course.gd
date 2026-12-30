class_name LearningCourse extends BaseGameData

# --- Exports ---

@export var title: String
@export var answer_font: Font
@export var topics: Dictionary[String, LearningTopic] = {}

# --- Public ---

func topic_for(source: LearningTopic) -> LearningTopic:
	if source == null:
		return null
	return topics.get(source.id)


func vocabulary() -> Dictionary[LearningQuestion, LearningTopic]:
	var pool: Dictionary[LearningQuestion, LearningTopic] = {}
	var seen: Dictionary[String, bool] = {}
	var sources: Array[LearningTopic] = []
	var longest: int = 0
	for topic: LearningTopic in topics.values():
		if Constants.LearningTag.MATH not in topic.tags:
			sources.append(topic)
			longest = maxi(longest, topic.questions.size())
	# Чередуем темы в порядке курса, независимо от маршрута панды.
	for row: int in longest:
		for topic: LearningTopic in sources:
			if row >= topic.questions.size():
				continue
			var question: LearningQuestion = topic.questions[row]
			if not seen.has(question.id):
				seen[question.id] = true
				pool[question] = topic
	return pool
