class_name GameAppShell extends BaseAppShell

# --- Constants ---

const CONTENT_CONFIG: String = "res://panda-content.json"
const GAME_STARTUP: String = "res://components/startup/game_startup.gd"

# --- Exports ---

@export var logs_open_by_default: bool = false
@export var cache_path: String = "user://content"

# --- @onready ---

@onready var progress_view: StartupProgressView = %ProgressView
@onready var log_view: BaseStartupLogView = %LogView

# --- State ---

var _patch_loader: ContentPatchLoader
var _game_startup: RefCounted

# --- Lifecycle ---

func _ready() -> void:
	progress_changed.connect(progress_view.present_progress)
	log_added.connect(_on_log_added)
	startup_failed.connect(_on_startup_failed)
	startup_completed.connect(_on_startup_completed)
	if FileAccess.file_exists(CONTENT_CONFIG):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONTENT_CONFIG))
		assert(parsed is Dictionary, "The AppShell build must include valid content settings.")
		_patch_loader = ContentPatchLoader.new(parsed, cache_path)
		_patch_loader.bytes_received.connect(_on_bytes_received)
		add_child(_patch_loader)
	if logs_open_by_default:
		show_logs()
	await start()

# --- Handlers ---

func _on_bytes_received(received: int, total: int) -> void:
	report_progress(float(received), float(total), "%s из %s" % [_size_text(received), _size_text(total)])


func _on_log_added(entry: StartupLogEntry) -> void:
	if log_view.visible:
		log_view.append_entry(entry)


func _on_startup_failed(_step_id: StringName, error: Error) -> void:
	progress_view.show_failure("Не удалось открыть игру. Игра закроется.")
	progress_view.retry_button.hide()
	await get_tree().create_timer(3.0, true, false, true).timeout
	get_tree().quit(error)


func _on_startup_completed() -> void:
	if _patch_loader != null and not _patch_loader.commit():
		write_log("Не удалось сохранить выбор версии игры.")
	write_log("Игра готова.")

# --- Public ---

func startup_steps() -> Array[StartupStep]:
	var steps: Array[StartupStep] = []
	if _patch_loader != null:
		steps.assign([
			StartupStep.new(&"check", "Проверяем обновления…", _check_updates, _patch_loader.is_configured),
			StartupStep.new(&"download", "Скачиваем обновление…", _download_update, _patch_loader.has_offer),
		])
	steps.append(StartupStep.new(&"mount", "Подключаем игру…", _prepare_game))
	return steps


func show_logs() -> void:
	log_view.replace_entries(log_entries())
	log_view.show()


func hide_logs() -> void:
	log_view.hide()

# --- Private ---

func _check_updates() -> Error:
	write_log(await _patch_loader.check())
	return OK


func _download_update() -> Error:
	write_log(await _patch_loader.download())
	return OK


func _prepare_game() -> Error:
	var total: float = 1.0 if _patch_loader == null else ContentPatchLoader.MOUNT_STEPS + 1.0
	report_progress(0.0, total)
	await get_tree().process_frame
	if _patch_loader != null:
		var error: Error = await _patch_loader.mount(report_progress.bind(total))
		if error != OK:
			write_log("Не удалось подключить пакет игры.")
			return error
	var script: Script = load(GAME_STARTUP) as Script
	if script == null:
		return ERR_CANT_OPEN
	_game_startup = script.new()
	var game_steps: Array[StartupStep] = _game_startup.call(&"startup_steps", self)
	append_startup_steps(game_steps)
	report_progress(total, total)
	await get_tree().process_frame
	return OK


func _size_text(bytes: int) -> String:
	if bytes >= 1024 * 1024:
		return "%.1f МБ" % (float(bytes) / (1024.0 * 1024.0))
	return "%d КБ" % roundi(float(bytes) / 1024.0)


class ContentPatchLoader extends Node:
	# --- Constants ---

	const EMBEDDED_BASE: String = "res://panda-base.bin"
	const MANIFEST_LIMIT: int = 32768
	const MANIFEST_TIMEOUT_SECONDS: float = 15.0
	const CACHE_MANIFEST: String = "current.json"
	const MAX_REDIRECTS: int = 4
	const MOUNT_STEPS: float = 2.0
	const VERIFY_BLOCK_BYTES: int = 256 * 1024
	const VERIFY_FRAME_BUDGET_USEC: int = 4000

	# --- Signals ---

	signal bytes_received(received: int, total: int)

	# --- State ---

	var _config: Dictionary
	var _cache_path: String
	var _request: HTTPRequest
	var _releases_url: String
	var _directory: String
	var _cached: Dictionary = {}
	var _offer: Dictionary = {}
	var _prepared: Dictionary = {}
	var _mounted: bool = false
	var _pending: bool = false
	var _request_error: Error = OK
	var _result: int
	var _status: int
	var _location: String
	var _body: PackedByteArray
	var _temporary_path: String
	var _offered_index: String

	# --- Lifecycle ---

	func _init(config: Dictionary, cache_path: String) -> void:
		_config = config
		_cache_path = cache_path


	func _ready() -> void:
		if OS.get_cmdline_user_args().has("--test-profile") and _cache_path.begins_with("user://"):
			return
		var channel: String = _config["channel"]
		assert(channel.is_valid_filename(), "The content channel must be a filename.")
		_releases_url = _config["releasesUrl"]
		assert(ContentPatchUtils.allowed_url(_releases_url, _allows_local_http()), "Invalid GitHub Releases URL.")
		_directory = ProjectSettings.globalize_path(_cache_path.path_join(channel))
		_temporary_path = _directory.path_join("download-%d.tmp" % OS.get_process_id())
		_request = HTTPRequest.new()
		_request.use_threads = true
		_request.max_redirects = 0
		add_child(_request)
		_request.request_completed.connect(_on_request_completed)


	func _exit_tree() -> void:
		if _pending:
			_request.cancel_request()
		if not _temporary_path.is_empty():
			_remove_temporary_file()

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

	func is_configured() -> bool:
		return _request != null


	func check() -> String:
		_cached = await _read_cache()
		# GitHub's Latest redirect can still point at the previous release just after publication.
		var index_url: String = "%s/latest/download/latest.json?check=%d" % [
			_releases_url, int(Time.get_unix_time_from_system()),
		]
		await _fetch(index_url, "", MANIFEST_LIMIT, MANIFEST_TIMEOUT_SECONDS)
		if _result != HTTPRequest.RESULT_SUCCESS or _status != HTTPClient.RESPONSE_OK:
			return "Не удалось проверить обновления (%s). Используем установленную игру." % _request_failure()
		_offered_index = _body.get_string_from_utf8()
		_offer = ContentPatchUtils.read_manifest(_offered_index, _config["channel"])
		if _offer.is_empty():
			return "Не удалось подтвердить обновление. Используем установленную игру."
		if int(_offer["revision"]) <= int(_cached.get("revision", _config["baseRevision"])):
			_offer.clear()
			return "Игра уже обновлена."
		return "Найдено обновление №%d." % int(_offer["revision"])


	func has_offer() -> bool:
		return not _offer.is_empty()


	func download() -> String:
		if DirAccess.make_dir_recursive_absolute(_directory) != OK:
			return "Не удалось сохранить обновление."
		var missing: Array[Dictionary] = []
		var total: int = 0
		for pack: Dictionary in _packs(_offer):
			if not await _has_pack(pack):
				missing.append(pack)
				total += int(pack["size"])
		var received: int = 0
		for pack: Dictionary in missing:
			await _fetch(_asset_url(pack), _temporary_path, int(pack["size"]), 0.0, received, total)
			if _result != HTTPRequest.RESULT_SUCCESS or _status != HTTPClient.RESPONSE_OK \
					or not await _matches_file(pack, _temporary_path):
				_remove_temporary_file()
				return "Не удалось скачать или проверить обновление. Используем установленную игру."
			if DirAccess.rename_absolute(_temporary_path, _pack_path(pack)) != OK:
				_remove_temporary_file()
				return "Не удалось сохранить обновление."
			received += int(pack["size"])
			bytes_received.emit(received, total)
		_prepared = _offer
		return "Комплект игры проверен."


	func mount(report: Callable) -> Error:
		if _mounted:
			report.call(MOUNT_STEPS)
			return OK
		var release: Dictionary = _prepared if not _prepared.is_empty() else _cached
		var base_path: String = EMBEDDED_BASE if release.is_empty() else _pack_path(release["base"])
		if base_path == EMBEDDED_BASE:
			base_path = await _local_embedded_base(report)
		report.call(1.0)
		await get_tree().process_frame
		if not ProjectSettings.load_resource_pack(base_path, true):
			return ERR_FILE_CORRUPT
		if not release.is_empty() and release["patch"] != null:
			if not ProjectSettings.load_resource_pack(_pack_path(release["patch"]), true):
				return ERR_FILE_CORRUPT
		_mounted = true
		report.call(MOUNT_STEPS)
		return OK


	func commit() -> bool:
		if _prepared.is_empty():
			return true
		var current: String = _directory.path_join(CACHE_MANIFEST)
		var temporary: String = _directory.path_join("manifest-%d.tmp" % OS.get_process_id())
		var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
		if file == null:
			return false
		var written: bool = file.store_string(_offered_index)
		file.close()
		if not written or DirAccess.rename_absolute(temporary, current) != OK:
			DirAccess.remove_absolute(temporary)
			return false
		_clean_cache()
		return true

	# --- Private ---

	func _clean_cache() -> void:
		var keep: Array[String] = []
		for pack: Dictionary in _packs(_prepared):
			keep.append("%s.pck" % String(pack["sha256"]))
		for filename: String in DirAccess.get_files_at(_directory):
			if filename.ends_with(".pck") and filename.length() == 68 and filename not in keep:
				DirAccess.remove_absolute(_directory.path_join(filename))


	func _read_cache() -> Dictionary:
		var file: FileAccess = FileAccess.open(_directory.path_join(CACHE_MANIFEST), FileAccess.READ)
		if file == null or file.get_length() > MANIFEST_LIMIT:
			return {}
		var data: Dictionary = ContentPatchUtils.read_manifest(file.get_as_text(), _config["channel"])
		if int(data.get("revision", 0)) < int(_config["baseRevision"]):
			return {}
		for pack: Dictionary in _packs(data):
			if not await _has_pack(pack):
				return {}
		return data


	func _fetch(url: String, destination: String, limit: int, timeout: float,
			received: int = 0, total: int = 0) -> void:
		var next_url: String = url
		var deadline: int = Time.get_ticks_msec() + int(timeout * 1000.0)
		for _redirect: int in range(MAX_REDIRECTS + 1):
			var remaining: float = float(deadline - Time.get_ticks_msec()) / 1000.0
			if timeout > 0.0 and remaining <= 0.0:
				_result = HTTPRequest.RESULT_TIMEOUT
				return
			await _fetch_once(next_url, destination, limit, remaining if timeout > 0.0 else 0.0, received, total)
			if _result != HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED or not ContentPatchUtils.allowed_url(_location, _allows_local_http()):
				return
			next_url = _location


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
				elif Time.get_ticks_msec() - progress_at >= 15000:
					_request.cancel_request()
					_pending = false
					_result = HTTPRequest.RESULT_TIMEOUT
				bytes_received.emit(received + mini(downloaded, limit), total)
			await get_tree().process_frame


	func _request_failure() -> String:
		if _request_error != OK:
			return error_string(_request_error)
		return "HTTP %d, код запроса %d" % [_status, _result]


	func _asset_url(pack: Dictionary) -> String:
		var is_base: bool = pack["sha256"] == _offer["base"]["sha256"]
		var kind: String = "base" if is_base else "patch"
		var revision: int = int(pack["revision"] if is_base else _offer["revision"])
		return "%s/download/panda-%s-r%d/%s-%s.pck" % [
			_releases_url, _config["channel"], revision, kind, pack["sha256"],
		]


	func _allows_local_http() -> bool:
		return OS.get_cmdline_user_args().has("--test-profile") and not _cache_path.begins_with("user://")


	func _packs(release: Dictionary) -> Array[Dictionary]:
		if release.is_empty():
			return []
		var result: Array[Dictionary] = [release["base"]]
		if release["patch"] != null:
			result.append(release["patch"])
		return result


	func _pack_path(pack: Dictionary) -> String:
		if pack["sha256"] == _config["baseSha256"]:
			return EMBEDDED_BASE
		return _directory.path_join("%s.pck" % String(pack["sha256"]))


	func _local_embedded_base(report: Callable) -> String:
		if _directory.is_empty() or DirAccess.make_dir_recursive_absolute(_directory) != OK:
			return EMBEDDED_BASE
		var metadata: Dictionary = {"sha256": _config["baseSha256"], "size": _config["baseSize"]}
		var path: String = _directory.path_join("%s.pck" % String(metadata["sha256"]))
		var cached: bool = FileAccess.file_exists(path)
		# Reserve copy and verification passes so a corrupt cached copy cannot reset the bar.
		var pass_weight: float = 1.0 / (3.0 if cached else 2.0)
		var copy_start: float = pass_weight if cached else 0.0
		if cached and await _matches_file(metadata, path, _report_base_pass.bind(report, 0.0, pass_weight)):
			return path
		# Seek in the extracted PCK, not in a compressed Android asset.
		var source: FileAccess = FileAccess.open(EMBEDDED_BASE, FileAccess.READ)
		var destination: FileAccess = FileAccess.open(_temporary_path, FileAccess.WRITE)
		var written: bool = source != null and destination != null
		if written:
			var total: int = source.get_length()
			while source.get_position() < total:
				var block: PackedByteArray = source.get_buffer(mini(1024 * 1024, total - source.get_position()))
				if block.is_empty() or not destination.store_buffer(block):
					written = false
					break
				_report_base_pass(float(source.get_position()) / total, report, copy_start, pass_weight)
				await get_tree().process_frame
			destination.close()
		var verification: Callable = _report_base_pass.bind(report, copy_start + pass_weight, pass_weight)
		if written and await _matches_file(metadata, _temporary_path, verification) \
				and DirAccess.rename_absolute(_temporary_path, path) == OK:
			return path
		_remove_temporary_file()
		return EMBEDDED_BASE


	func _has_pack(pack: Dictionary) -> bool:
		var path: String = _pack_path(pack)
		if path == EMBEDDED_BASE:
			return int(pack["size"]) == int(_config["baseSize"])
		return await _matches_file(pack, path)


	func _matches_file(pack: Dictionary, path: String, report: Callable = Callable()) -> bool:
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		var size: int = int(pack["size"])
		if file == null or file.get_length() != size or not ContentPatchUtils.is_game_pack(file):
			return false
		file.seek(0)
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
				if report.is_valid():
					report.call(float(file.get_position()) / size)
				await get_tree().process_frame
				yield_at = Time.get_ticks_usec() + VERIFY_FRAME_BUDGET_USEC
		return file.get_length() == size and digest.finish().hex_encode() == pack["sha256"]


	func _report_base_pass(fraction: float, report: Callable, offset: float, weight: float) -> void:
		report.call(offset + fraction * weight)


	func _remove_temporary_file() -> void:
		if FileAccess.file_exists(_temporary_path):
			DirAccess.remove_absolute(_temporary_path)
