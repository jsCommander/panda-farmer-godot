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
