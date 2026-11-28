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


func validate(minimum_questions: int = 3) -> PackedStringArray:
	var errors: PackedStringArray = []
	if id.strip_edges().is_empty() or title.strip_edges().is_empty() \
			or description.strip_edges().is_empty() or instruction.strip_edges().is_empty():
		errors.append("Learning topic needs an id, title, description and instruction.")
	if tags.is_empty():
		errors.append("Learning topic needs at least one tag.")
	var seen_tags: Dictionary[int, bool] = {}
	for tag: Constants.LearningTag in tags:
		if not Constants.LearningTag.values().has(tag) or seen_tags.has(tag):
			errors.append("Learning topic tags must be unique values from Constants.LearningTag.")
		seen_tags[tag] = true
	errors.append_array(_validate_questions(questions, minimum_questions))
	return errors

# --- Private ---

func _validate_questions(values: Array[LearningQuestion], minimum: int) -> PackedStringArray:
	var errors: PackedStringArray = []
	var ids: Dictionary[String, bool] = {}
	var texts: Dictionary[String, bool] = {}
	var answers: Dictionary[String, bool] = {}
	var english_letters: RegEx = RegEx.create_from_string("[A-Za-z]")
	if values.size() < minimum:
		errors.append("Topic needs at least %d questions." % minimum)
	for question: LearningQuestion in values:
		if question == null:
			errors.append("Topic contains a null question.")
			continue
		var text_key: String = question.text.strip_edges().to_lower()
		var answer_key: String = question.correct_answer.strip_edges().to_lower()
		errors.append_array(question.validate())
		if tags.has(Constants.LearningTag.WORDS_IN_CONTEXT) and english_letters.search(question.text) != null:
			errors.append("Context question %s must use a Russian prompt; English belongs in the answer options." % question.id)
		if ids.has(question.id) or texts.has(text_key):
			errors.append("Duplicate question ID or text: " + question.id)
		ids[question.id] = true
		texts[text_key] = true
		answers[answer_key] = true
	if answers.size() < 3:
		errors.append("Topic needs at least three distinct answers for its options.")
	return errors
