class_name StartupLogEntry extends RefCounted

# --- Enums ---

enum Level { INFO, WARNING, ERROR }

# --- State ---

var elapsed_ms: int
var stage: StringName
var message: String
var level: Level

# --- Lifecycle ---

func _init(time_ms: int, step: StringName, text: String, severity: Level) -> void:
	elapsed_ms = time_ms
	stage = step
	message = text
	level = severity
