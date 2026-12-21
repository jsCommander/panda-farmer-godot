class_name StartupStep extends RefCounted

# --- State ---

var id: StringName
var title: String
var handler: Callable
var condition: Callable

# --- Lifecycle ---

func _init(step_id: StringName, label: String, action: Callable, enabled: Callable = Callable()) -> void:
	id = step_id
	title = label
	handler = action
	condition = enabled
