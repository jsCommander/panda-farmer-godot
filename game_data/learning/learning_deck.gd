class_name LearningDeck extends BaseGameData

# --- Exports ---

@export var title: String
@export var instruction: String
@export var entries: Array[LearningEntry] = []
## Compact, subject-independent authoring for larger courses. Use these OR entries.
# Keep the default's Variant type packed too: an Array default makes editor
# placeholders discard authored strings when resources are exported to binary.
@export var prompts: PackedStringArray = PackedStringArray()
@export var answers: PackedStringArray = PackedStringArray()
## Authored, subject-independent challenge tiers. No runtime subject/id checks.
@export var challenge_prompts: PackedStringArray = PackedStringArray()
@export var challenge_answers: PackedStringArray = PackedStringArray()
@export var master_prompts: PackedStringArray = PackedStringArray()
@export var master_answers: PackedStringArray = PackedStringArray()


# --- Public ---

func difficulty(tier: int) -> LearningDeck:
	if tier == 0 or (challenge_prompts.is_empty() if tier == 1 else master_prompts.is_empty()):
		return self
	var result: LearningDeck = LearningDeck.new()
	result.id = id + "_tier_%d" % tier
	result.title = title
	result.instruction = instruction
	result.prompts = challenge_prompts if tier == 1 else master_prompts
	result.answers = challenge_answers if tier == 1 else master_answers
	return result


func question_entries() -> Array[LearningEntry]:
	if prompts.is_empty():
		return entries
	var result: Array[LearningEntry] = []
	for index: int in mini(prompts.size(), answers.size()):
		var entry: LearningEntry = LearningEntry.new()
		entry.id = "%s_%d" % [id, index]
		entry.prompt = prompts[index]
		entry.answer = answers[index]
		result.append(entry)
	return result


func validate(minimum_entries: int) -> PackedStringArray:
	var errors: PackedStringArray = []
	var ids: Dictionary[String, bool] = {}
	var seen_prompts: Dictionary[String, bool] = {}
	var seen_answers: Dictionary[String, bool] = {}
	if prompts.size() != answers.size() or (not prompts.is_empty() and not entries.is_empty()):
		errors.append("Use entries or equally sized prompt/answer columns, not both.")
	var questions: Array[LearningEntry] = question_entries()
	if questions.size() < minimum_entries:
		errors.append("Deck needs at least %d entries." % minimum_entries)
	for entry: LearningEntry in questions:
		if entry == null:
			errors.append("Deck contains a null entry.")
			continue
		var prompt_key: String = entry.prompt.strip_edges().to_lower()
		var answer_key: String = entry.answer.strip_edges().to_lower()
		if entry.id.is_empty() or prompt_key.is_empty() or answer_key.is_empty():
			errors.append("Entry id, prompt and answer must not be empty.")
		if ids.has(entry.id) or seen_prompts.has(prompt_key) or seen_answers.has(answer_key):
			errors.append("Duplicate id, prompt or answer: %s" % entry.id)
		ids[entry.id] = true
		seen_prompts[prompt_key] = true
		seen_answers[answer_key] = true
	return errors
