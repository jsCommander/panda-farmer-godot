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


static func number_shortcut(index: int) -> Shortcut:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = (KEY_1 + index) as Key
	var shortcut: Shortcut = Shortcut.new()
	shortcut.events = [event]
	return shortcut
