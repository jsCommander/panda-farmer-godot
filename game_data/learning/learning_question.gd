class_name LearningQuestion extends BaseGameData

# --- Exports ---

@export_multiline var text: String
@export var correct_answer: String

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id.strip_edges().is_empty() or text.strip_edges().is_empty() or correct_answer.strip_edges().is_empty():
		errors.append("Question needs an id, text and correct answer.")
	return errors
