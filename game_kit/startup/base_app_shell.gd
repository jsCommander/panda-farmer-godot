@abstract
class_name BaseAppShell extends Node

# --- Signals ---

signal progress_changed(progress: StartupProgress)
signal log_added(entry: StartupLogEntry)
signal startup_failed(step_id: StringName, error: Error)
signal startup_completed

# --- State ---

var _started_ms: int
var _steps: Array[StartupStep] = []
var _step_ids: Dictionary[StringName, bool] = {}
var _cursor: int = -1
var _active_step: StartupStep
var _failed: bool = false
var _entries: Array[StartupLogEntry] = []

# --- Lifecycle ---

func _enter_tree() -> void:
	_started_ms = Time.get_ticks_msec()

# --- Public ---

@abstract func startup_steps() -> Array[StartupStep]


func start() -> void:
	assert(_cursor == -1, "Start the shell once; use retry_failed_step() after a failure.")
	_cursor = 0
	append_startup_steps(startup_steps())
	await _run_steps()


func append_startup_steps(steps: Array[StartupStep]) -> void:
	for step: StartupStep in steps:
		assert(step != null and not step.id.is_empty() and step.handler.is_valid(),
			"Every startup step needs an id and a valid handler.")
		assert(not _step_ids.has(step.id), "Duplicate startup step id: %s" % step.id)
		_step_ids[step.id] = true
	_steps.append_array(steps)


func retry_failed_step() -> void:
	assert(_failed, "Retry requires a failed startup step.")
	_failed = false
	await _run_steps()


func report_progress(completed: float, total: float, detail: String = "") -> void:
	assert(_active_step != null, "Report progress from an active startup step.")
	assert(is_finite(completed) and is_finite(total) and total >= 0.0, "Invalid startup progress.")
	var sample: StartupProgress = StartupProgress.new(_active_step.id, _active_step.title,
		clampf(completed, 0.0, total), total, detail)
	progress_changed.emit(sample)


func write_log(message: String, level: StartupLogEntry.Level = StartupLogEntry.Level.INFO) -> void:
	var step_id: StringName = _active_step.id if _active_step != null else &""
	var entry: StartupLogEntry = StartupLogEntry.new(Time.get_ticks_msec() - _started_ms, step_id, message, level)
	_entries.append(entry)
	log_added.emit(entry)
	if level == StartupLogEntry.Level.ERROR:
		Log.log_error("AppShell", message)
	else:
		Log.log_info("AppShell", message)


func log_entries() -> Array[StartupLogEntry]:
	return _entries.duplicate()

# --- Private ---

func _run_steps() -> void:
	while _cursor < _steps.size():
		var step: StartupStep = _steps[_cursor]
		if step.condition.is_valid() and not step.condition.call():
			_cursor += 1
			continue
		_active_step = step
		report_progress(0.0, 0.0)
		write_log(step.title)
		var error: Error = await step.handler.call()
		if error != OK:
			write_log("%s: %s" % [step.id, error_string(error)], StartupLogEntry.Level.ERROR)
			_active_step = null
			_failed = true
			startup_failed.emit(step.id, error)
			return
		_active_step = null
		_cursor += 1
	startup_completed.emit()
