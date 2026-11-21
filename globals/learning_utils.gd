class_name LearningUtils extends RefCounted

# --- Public ---


static func shuffled_copy(values: Array, rng: RandomNumberGenerator) -> Array:
	var result: Array = values.duplicate()
	for index: int in range(result.size() - 1, 0, -1):
		var other: int = rng.randi_range(0, index)
		var value: Variant = result[index]
		result[index] = result[other]
		result[other] = value
	return result


static func accuracy(correct: int, total: int) -> int:
	return roundi(100.0 * correct / total) if total > 0 else 0


static func is_topic_learned(topic: LearningTopic, progress: Dictionary[String, QuestionProgress]) -> bool:
	if topic == null or topic.questions.is_empty():
		return false
	for question: LearningQuestion in topic.questions:
		var history: QuestionProgress = progress.get(question.id)
		if history == null or history.shown_count < Constants.LEARNING_CONFIDENT_MIN_ANSWERS \
				or history.accuracy_percent() < Constants.LEARNING_CONFIDENT_ACCURACY:
			return false
	return true


static func number_shortcut(index: int) -> Shortcut:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = (KEY_1 + index) as Key
	var shortcut: Shortcut = Shortcut.new()
	shortcut.events = [event]
	return shortcut
