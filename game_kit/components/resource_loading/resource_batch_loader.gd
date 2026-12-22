class_name ResourceBatchLoader extends Node

# --- State ---

var _thread: Thread
var _lock: Mutex = Mutex.new()
var _completed: int
var _cancelled: bool

# --- Lifecycle ---

func _exit_tree() -> void:
	if _thread == null:
		return
	_lock.lock()
	_cancelled = true
	_lock.unlock()
	_thread.wait_to_finish()
	_thread = null

# --- Public ---

func load_paths(paths: Array[String], scope: String, progress: Callable = Callable()) -> Array[Resource]:
	assert(is_inside_tree() and _thread == null, "Run one resource batch at a time from the scene tree.")
	var tree: SceneTree = get_tree()
	if not OS.has_feature("threads"):
		var resources: Array[Resource] = []
		for path: String in paths:
			await tree.process_frame
			if not is_inside_tree():
				return []
			var resource: Resource = _read(path, scope, resources.size() + 1, paths.size())
			if resource == null:
				return []
			resources.append(resource)
			if progress.is_valid():
				progress.call(resources.size(), paths.size())
		return resources

	# A plain Thread avoids the nested preload() LoadToken leak in Godot 4.7 (#120661).
	_completed = 0
	_cancelled = false
	_thread = Thread.new()
	var error: Error = _thread.start(_load_batch.bind(paths, scope), Thread.PRIORITY_LOW)
	if error != OK:
		_thread = null
		Log.log_error(scope, "Could not start resource loading: %s" % error_string(error))
		return []
	var reported: int = 0
	while _thread != null and _thread.is_alive():
		await tree.process_frame
		if _thread == null:
			return []
		_lock.lock()
		var completed: int = _completed
		_lock.unlock()
		if completed != reported and progress.is_valid():
			progress.call(completed, paths.size())
		reported = completed
	if _thread == null:
		return []
	var result: Array[Resource] = _thread.wait_to_finish()
	_thread = null
	if result.size() > reported and progress.is_valid():
		progress.call(result.size(), paths.size())
	return result

# --- Private ---

func _load_batch(paths: Array[String], scope: String) -> Array[Resource]:
	var resources: Array[Resource] = []
	for path: String in paths:
		_lock.lock()
		var cancelled: bool = _cancelled
		_lock.unlock()
		if cancelled:
			return []
		var resource: Resource = _read(path, scope, resources.size() + 1, paths.size())
		if resource == null:
			return []
		resources.append(resource)
		_lock.lock()
		_completed = resources.size()
		_lock.unlock()
	return resources


static func _read(path: String, scope: String, number: int, total: int) -> Resource:
	var log_path: String
	var started_at: int
	if Log.is_debug_enabled():
		log_path = ResourceUID.ensure_path(path)
		Log.log_debug(scope, "Loading resource %d/%d: %s" % [number, total, log_path])
		started_at = Time.get_ticks_msec()
	var resource: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else null
	if resource == null:
		Log.log_error(scope, "Could not load resource: %s" % ResourceUID.ensure_path(path))
	elif not log_path.is_empty():
		Log.log_debug(scope, "Loaded in %d ms: %s" % [Time.get_ticks_msec() - started_at, log_path])
	return resource
