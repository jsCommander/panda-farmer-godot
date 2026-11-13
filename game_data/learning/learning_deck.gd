class_name LearningDeck extends BaseGameData

@export var title: String
@export var instruction: String
@export var entries: Array[LearningEntry] = []


func validate(minimum_entries: int) -> PackedStringArray:
	var errors: PackedStringArray = []
	var ids: Dictionary[String, bool] = {}
	var prompts: Dictionary[String, bool] = {}
	var answers: Dictionary[String, bool] = {}
	if entries.size() < minimum_entries:
		errors.append("Deck needs at least %d entries." % minimum_entries)
	for entry: LearningEntry in entries:
		if entry == null:
			errors.append("Deck contains a null entry.")
			continue
		var prompt_key: String = entry.prompt.strip_edges().to_lower()
		var answer_key: String = entry.answer.strip_edges().to_lower()
		if entry.id.is_empty() or prompt_key.is_empty() or answer_key.is_empty():
			errors.append("Entry id, prompt and answer must not be empty.")
		if ids.has(entry.id) or prompts.has(prompt_key) or answers.has(answer_key):
			errors.append("Duplicate id, prompt or answer: %s" % entry.id)
		ids[entry.id] = true
		prompts[prompt_key] = true
		answers[answer_key] = true
	return errors
