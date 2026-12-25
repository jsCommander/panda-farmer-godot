@abstract
class_name BaseAppShell extends Node

# --- Constants ---

const MAX_REDIRECTS: int = 4
const DOWNLOAD_IDLE_MS: int = 15000
const DNS_PROBE_MS: int = 1000
const REQUEST_RESULTS: Dictionary[int, String] = {
	HTTPRequest.RESULT_SUCCESS: "RESULT_SUCCESS",
	HTTPRequest.RESULT_CHUNKED_BODY_SIZE_MISMATCH: "RESULT_CHUNKED_BODY_SIZE_MISMATCH",
	HTTPRequest.RESULT_CANT_CONNECT: "RESULT_CANT_CONNECT",
	HTTPRequest.RESULT_CANT_RESOLVE: "RESULT_CANT_RESOLVE",
	HTTPRequest.RESULT_CONNECTION_ERROR: "RESULT_CONNECTION_ERROR",
	HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR: "RESULT_TLS_HANDSHAKE_ERROR",
	HTTPRequest.RESULT_NO_RESPONSE: "RESULT_NO_RESPONSE",
	HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED: "RESULT_BODY_SIZE_LIMIT_EXCEEDED",
	HTTPRequest.RESULT_BODY_DECOMPRESS_FAILED: "RESULT_BODY_DECOMPRESS_FAILED",
	HTTPRequest.RESULT_REQUEST_FAILED: "RESULT_REQUEST_FAILED",
	HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN: "RESULT_DOWNLOAD_FILE_CANT_OPEN",
	HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR: "RESULT_DOWNLOAD_FILE_WRITE_ERROR",
	HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED: "RESULT_REDIRECT_LIMIT_REACHED",
	HTTPRequest.RESULT_TIMEOUT: "RESULT_TIMEOUT",
}
const VERIFY_BLOCK_BYTES: int = 256 * 1024
const VERIFY_FRAME_BUDGET_USEC: int = 4000

# --- Signals ---

signal bytes_received(received: int, total: int)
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
var _step_complete: bool = false
var _failed: bool = false
var _entries: Array[StartupLogEntry] = []

var _request: HTTPRequest
var _pending: bool = false
var _request_error: Error = OK
var _result: int
var _status: int
var _location: String
var _body: PackedByteArray

# --- Lifecycle ---

func _enter_tree() -> void:
	_started_ms = Time.get_ticks_msec()


func _exit_tree() -> void:
	if _pending:
		_request.cancel_request()

# --- Handlers ---

func _on_request_completed(result: int, status: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	_result = result
	_status = status
	_body = body
	if result == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED:
		for header: String in headers:
			if header.to_lower().begins_with("location:"):
				_location = header.substr(9).strip_edges()
				break
	_pending = false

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
	_step_complete = total > 0.0 and sample.completed == total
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


func read_json(path: String) -> Variant:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	return JSON.parse_string(file.get_as_text()) if file != null else null


func mount_pack(path: String) -> bool:
	return ProjectSettings.load_resource_pack(path, true)


func download_file(url: String, destination: String, limit: int, timeout: float, allow_redirect: Callable,
		received: int = 0, total: int = 0) -> bool:
	if _request == null:
		_request = HTTPRequest.new()
		_request.use_threads = true
		_request.max_redirects = 0
		add_child(_request)
		_request.request_completed.connect(_on_request_completed)
	var next_url: String = url
	var deadline: int = Time.get_ticks_msec() + int(timeout * 1000.0)
	for redirect: int in range(MAX_REDIRECTS + 1):
		# Signed redirects can contain credentials. Keep only the host and port.
		var authority: String = next_url.get_slice("?", 0).get_slice("#", 0).get_slice("/", 2)
		var host: String = authority.rsplit("@", true, 1)[-1]
		var started: int = Time.get_ticks_msec()
		var context: String = "GET %s redirect=%d" % [host, redirect]
		var remaining: float = float(deadline - Time.get_ticks_msec()) / 1000.0
		if timeout > 0.0 and remaining <= 0.0:
			_status = 0
			_result = HTTPRequest.RESULT_TIMEOUT
			write_log("%s: истёк общий тайм-аут %.1f с" % [context, timeout])
			return false
		await _fetch_once(next_url, destination, limit, remaining if timeout > 0.0 else 0.0, received, total)
		var elapsed: int = Time.get_ticks_msec() - started
		var transferred: int = _request.get_downloaded_bytes() if _request_error == OK else 0
		var outcome: String = "HTTP %d" % _status if _result == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED else request_failure()
		var budget: String = "timeout=%.2fs" % remaining if timeout > 0 else "idle_timeout=%dms" % DOWNLOAD_IDLE_MS
		write_log("%s: %s, %d ms, bytes=%d, limit=%d, %s" % [context, outcome, elapsed, transferred, limit, budget])
		if _request_error != OK:
			return false
		if _result == HTTPRequest.RESULT_SUCCESS:
			return _status == HTTPClient.RESPONSE_OK
		if _result == HTTPRequest.RESULT_CANT_RESOLVE:
			await _log_dns(host.get_slice(":", 0))
		if _result != HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED:
			return false
		if redirect == MAX_REDIRECTS:
			write_log("Достигнут лимит перенаправлений: %d" % MAX_REDIRECTS)
			return false
		if _location.is_empty() or not allow_redirect.call(_location):
			write_log("Нет заголовка Location." if _location.is_empty() else "Адрес перенаправления запрещён.")
			return false
		next_url = _location
	return false


func response_text() -> String:
	return _body.get_string_from_utf8()


func request_failure() -> String:
	if _request_error != OK:
		return "HTTPRequest.request: %s (%d)" % [error_string(_request_error), _request_error]
	return "HTTP %d, %s (%d)" % [_status, REQUEST_RESULTS[_result], _result]


func extract_file(from_path: String, to_path: String) -> Error:
	var source: FileAccess = FileAccess.open(from_path, FileAccess.READ)
	var destination: FileAccess = FileAccess.open(to_path, FileAccess.WRITE)
	if source == null or destination == null:
		return ERR_CANT_OPEN
	var total: int = source.get_length()
	while source.get_position() < total:
		var block: PackedByteArray = source.get_buffer(mini(1024 * 1024, total - source.get_position()))
		if block.is_empty() or not destination.store_buffer(block):
			return ERR_FILE_CANT_WRITE
		bytes_received.emit(source.get_position(), total)
		await get_tree().process_frame
	destination.close()
	return OK


func verify_file(path: String, size: int, sha256: String, verified: int, total: int) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != size:
		return false
	var digest: HashingContext = HashingContext.new()
	if digest.start(HashingContext.HASH_SHA256) != OK:
		return false
	var yield_at: int = Time.get_ticks_usec() + VERIFY_FRAME_BUDGET_USEC
	while file.get_position() < size:
		var count: int = mini(VERIFY_BLOCK_BYTES, size - file.get_position())
		var block: PackedByteArray = file.get_buffer(count)
		if block.size() != count or digest.update(block) != OK:
			return false
		if Time.get_ticks_usec() >= yield_at:
			bytes_received.emit(verified + file.get_position(), total)
			await get_tree().process_frame
			yield_at = Time.get_ticks_usec() + VERIFY_FRAME_BUDGET_USEC
	return file.get_length() == size and digest.finish().hex_encode() == sha256

# --- Private ---

func _log_dns(host: String) -> void:
	# HTTPRequest doesn't expose getaddrinfo errors. Probe each family after the failure.
	var jobs: Dictionary[String, int] = {
		"IPv4": IP.resolve_hostname_queue_item(host, IP.TYPE_IPV4),
		"IPv6": IP.resolve_hostname_queue_item(host, IP.TYPE_IPV6),
		"ANY": IP.resolve_hostname_queue_item(host, IP.TYPE_ANY),
	}
	var started: int = Time.get_ticks_msec()
	var results: PackedStringArray = []
	for family: String in jobs:
		var job: int = jobs[family]
		if job == IP.RESOLVER_INVALID_ID:
			results.append(family + "=QUEUE_FULL")
			continue
		while IP.get_resolve_item_status(job) == IP.RESOLVER_STATUS_WAITING and Time.get_ticks_msec() - started < DNS_PROBE_MS:
			await get_tree().process_frame
		match IP.get_resolve_item_status(job):
			IP.RESOLVER_STATUS_DONE:
				results.append(family + "=OK")
			IP.RESOLVER_STATUS_WAITING:
				results.append(family + "=TIMEOUT")
			_:
				results.append(family + "=FAILED")
		IP.erase_resolve_item(job)
	write_log("DNS %s: повторная проверка за %d ms: %s" % [host, Time.get_ticks_msec() - started, ", ".join(results)])


func _fetch_once(url: String, destination: String, limit: int, timeout: float, received: int, total: int) -> void:
	_result = HTTPRequest.RESULT_CANT_CONNECT
	_status = 0
	_location = ""
	_body = PackedByteArray()
	_request.download_file = destination
	_request.body_size_limit = limit
	_request.timeout = timeout
	_request_error = _request.request(url)
	_pending = _request_error == OK
	var progress_at: int = Time.get_ticks_msec()
	var previous_bytes: int = 0
	while _pending:
		if not destination.is_empty():
			var downloaded: int = _request.get_downloaded_bytes()
			if downloaded != previous_bytes:
				progress_at = Time.get_ticks_msec()
				previous_bytes = downloaded
			elif Time.get_ticks_msec() - progress_at >= DOWNLOAD_IDLE_MS:
				write_log("Нет новых данных %d ms, получено %d байт." % [DOWNLOAD_IDLE_MS, previous_bytes])
				_request.cancel_request()
				_pending = false
				_result = HTTPRequest.RESULT_TIMEOUT
			bytes_received.emit(received + mini(downloaded, limit), total)
		await get_tree().process_frame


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
		if not _step_complete:
			report_progress(1.0, 1.0)
		if is_inside_tree() and _cursor + 1 < _steps.size():
			await get_tree().process_frame
		_active_step = null
		_cursor += 1
	startup_completed.emit()
