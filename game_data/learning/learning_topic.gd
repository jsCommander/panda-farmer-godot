class_name LearningTopic extends BaseGameData

# --- Exports ---

@export var title: String
@export var tags: Array[Constants.LearningTag] = []
@export_multiline var description: String
@export var instruction: String
@export var questions: Array[LearningQuestion] = []

# --- Public ---

func has_question(question_id: String) -> bool:
	for question: LearningQuestion in questions:
		if question != null and question.id == question_id:
			return true
	return false
