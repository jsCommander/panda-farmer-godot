class_name QuestionProgress extends RefCounted

# --- Constants ---

const MAX_COUNT: int = 1_000_000_000
const MAX_TIMESTAMP: int = 9_000_000_000

# --- State ---

var shown_count: int = 0
var correct_count: int = 0
var last_checked_at: int = 0
var correct_streak: int = 0

# --- Public ---

func record(is_correct: bool, checked_at: int) -> void:
	if shown_count < MAX_COUNT:
		shown_count += 1
		correct_count += int(is_correct)
	correct_streak = mini(correct_streak + 1, correct_count) if is_correct else 0
	last_checked_at = clampi(checked_at, 0, MAX_TIMESTAMP)


func accuracy_percent() -> float:
	return 100.0 * correct_count / shown_count if shown_count > 0 else 0.0


func is_due(now: int, interval: int) -> bool:
	return shown_count > 0 and now >= last_checked_at and now - last_checked_at >= interval


func serialize() -> Dictionary:
	return {
		"shown_count": shown_count,
		"correct_count": correct_count,
		"last_checked_at": last_checked_at,
		"correct_streak": correct_streak,
	}


func restore(data: Dictionary) -> void:
	shown_count = SaveUtils.safe_int(data.get("shown_count"), 0, 0, MAX_COUNT)
	correct_count = SaveUtils.safe_int(data.get("correct_count"), 0, 0, shown_count)
	last_checked_at = SaveUtils.safe_int(data.get("last_checked_at"), 0, 0, MAX_TIMESTAMP) if shown_count > 0 else 0
	correct_streak = SaveUtils.safe_int(data.get("correct_streak"), 0, 0, correct_count)


func copy() -> QuestionProgress:
	var result: QuestionProgress = QuestionProgress.new()
	result.restore(serialize())
	return result
