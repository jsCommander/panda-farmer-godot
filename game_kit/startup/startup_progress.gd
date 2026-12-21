class_name StartupProgress extends RefCounted

# --- State ---

var step: StringName
var title: String
var completed: float
var total: float
var detail: String

# --- Lifecycle ---

func _init(step_id: StringName, label: String, done: float, maximum: float, description: String) -> void:
	step = step_id
	title = label
	completed = done
	total = maximum
	detail = description
