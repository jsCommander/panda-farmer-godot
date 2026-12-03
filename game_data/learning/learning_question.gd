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
	var words: PackedStringArray = correct_answer.replace("\n", " ").replace("\r", " ").replace("\t", " ").split(" ", false)
	if words.size() > 3:
		errors.append("Question %s answer must contain at most 3 words (%d): %s" % [id, words.size(), correct_answer])
	return errors
