class_name LearningQuestion extends BaseGameData

# --- Exports ---

@export_multiline var text: String
@export var correct_answer: String

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id.strip_edges().is_empty() or text.strip_edges().is_empty() or correct_answer.strip_edges().is_empty():
		errors.append("Question needs an id, text and correct answer.")
	var russian_letters: RegEx = RegEx.create_from_string("[А-Яа-яЁё]")
	if russian_letters.search(correct_answer) != null:
		errors.append("Question %s must use an English or numeric answer, not Russian." % id)
	return errors
