class_name ContentInstaller extends Node

# --- Constants ---

const EMBEDDED_BASE: String = "res://panda-base.bin"
const MANIFEST_LIMIT: int = 32768
const MANIFEST_TIMEOUT_SECONDS: float = 15.0
const CACHE_MANIFEST: String = "current.json"
const MAX_REDIRECTS: int = 4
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
var _missing: Array[Dictionary] = []
var _pending: bool = false
var _request_error: Error = OK
var _result: int
var _status: int
var _location: String
var _body: PackedByteArray
var _temporary_path: String
var _offered_index: String
var _pending_files: Array[Dictionary] = []
var _embedded_path: String = EMBEDDED_BASE
var _skip_update: bool = false
var _rollback_path: String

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
	_rollback_path = _directory.path_join("use-installed")
	_skip_update = FileAccess.file_exists(_rollback_path)
	if _skip_update:
		DirAccess.remove_absolute(_rollback_path)
	_cached = _read_cache()
	_request = HTTPRequest.new()
	_request.use_threads = true
	_request.max_redirects = 0
	add_child(_request)
	_request.request_completed.connect(_on_request_completed)


func _exit_tree() -> void:
	if _pending:
		_request.cancel_request()
	_discard_files()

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
	return _request != null and not _skip_update


func check() -> String:
	# GitHub's Latest redirect can still point at the previous release just after publication.
	var index_url: String = "%s/latest/download/latest.json?check=%d" % [
		_releases_url, int(Time.get_unix_time_from_system()),
	]
	await _fetch(index_url, "", MANIFEST_LIMIT, MANIFEST_TIMEOUT_SECONDS)
	if _result != HTTPRequest.RESULT_SUCCESS or _status != HTTPClient.RESPONSE_OK:
		return "Не удалось проверить обновления (%s)." % _request_failure()
	_offered_index = _body.get_string_from_utf8()
	_offer = ContentPatchUtils.read_manifest(_offered_index, _config["channel"])
	if _offer.is_empty():
		return "Не удалось подтвердить обновление."
	if int(_offer["revision"]) <= int(_cached.get("revision", _config["baseRevision"])):
		_offer.clear()
		return ""
	# Only reuse files belonging to the committed release or the bundled base.
	# A matching filename left by an interrupted update isn't a receipt.
	var installed: Dictionary[String, int] = {_config["baseSha256"]: int(_config["baseSize"])}
	for pack: Dictionary in _packs(_cached):
		installed[pack["sha256"]] = int(pack["size"])
	for pack: Dictionary in _packs(_offer):
		if not installed.has(pack["sha256"]):
			_missing.append(pack)
		elif installed[pack["sha256"]] != int(pack["size"]):
			return "Не удалось подтвердить обновление."
	return ""


func needs_download() -> bool:
	return not _missing.is_empty()


func download() -> String:
	if DirAccess.make_dir_recursive_absolute(_directory) != OK:
		return "Не удалось сохранить обновление."
	var total: int = 0
	for pack: Dictionary in _missing:
		total += int(pack["size"])
	var received: int = 0
	for pack: Dictionary in _missing:
		var destination: String = _staging_path(pack)
		_pending_files.append(pack)
		await _fetch(_asset_url(pack), destination, int(pack["size"]), 0.0, received, total)
		if _result != HTTPRequest.RESULT_SUCCESS or _status != HTTPClient.RESPONSE_OK:
			return "Не удалось скачать обновление."
		received += int(pack["size"])
		bytes_received.emit(received, total)
	return ""


func needs_extraction() -> bool:
	var release: Dictionary = _offer if not _offer.is_empty() else _cached
	if _directory.is_empty() or (not release.is_empty() and _pack_path(release["base"]) != EMBEDDED_BASE):
		return false
	var metadata: Dictionary = {"sha256": _config["baseSha256"], "size": _config["baseSize"]}
	var path: String = _local_path(metadata)
	if _has_header(metadata, path):
		_embedded_path = path
		return false
	return true


func extract() -> String:
	if DirAccess.make_dir_recursive_absolute(_directory) != OK:
		return "Не удалось создать папку игры."
	var pack: Dictionary = {"sha256": _config["baseSha256"], "size": _config["baseSize"]}
	_pending_files.append(pack)
	var source: FileAccess = FileAccess.open(EMBEDDED_BASE, FileAccess.READ)
	var destination: FileAccess = FileAccess.open(_staging_path(pack), FileAccess.WRITE)
	if source == null or destination == null:
		return "Не удалось извлечь игру."
	var total: int = source.get_length()
	while source.get_position() < total:
		var block: PackedByteArray = source.get_buffer(mini(1024 * 1024, total - source.get_position()))
		if block.is_empty() or not destination.store_buffer(block):
			return "Не удалось сохранить игру."
		bytes_received.emit(source.get_position(), total)
		await get_tree().process_frame
	destination.close()
	return ""


func needs_verification() -> bool:
	return not _pending_files.is_empty()


func verify() -> String:
	var total: int = 0
	for pack: Dictionary in _pending_files:
		total += int(pack["size"])
	var verified: int = 0
	for pack: Dictionary in _pending_files:
		var staged: String = _staging_path(pack)
		if not await _matches_file(pack, staged, verified, total):
			return "Пакет игры повреждён."
		var path: String = _local_path(pack)
		if DirAccess.rename_absolute(staged, path) != OK:
			return "Не удалось сохранить пакет игры."
		if _pack_path(pack) == EMBEDDED_BASE:
			_embedded_path = path
		verified += int(pack["size"])
		bytes_received.emit(verified, total)
	_pending_files.clear()
	return ""


func use_installed() -> void:
	_discard_files()
	_missing.clear()
	_offer.clear()


func has_update() -> bool:
	return not _offer.is_empty()


func has_installed_update() -> bool:
	return not _cached.is_empty()


func request_rollback() -> bool:
	if DirAccess.make_dir_recursive_absolute(_directory) != OK:
		return false
	var marker: FileAccess = FileAccess.open(_rollback_path, FileAccess.WRITE)
	return marker != null


func mount() -> Error:
	var release: Dictionary = _offer if has_update() else _cached
	var base_path: String = EMBEDDED_BASE if release.is_empty() else _pack_path(release["base"])
	if base_path == EMBEDDED_BASE:
		base_path = _embedded_path
	if not ProjectSettings.load_resource_pack(base_path, true):
		return ERR_FILE_CORRUPT
	if not release.is_empty() and release["patch"] != null:
		if not ProjectSettings.load_resource_pack(_pack_path(release["patch"]), true):
			return ERR_FILE_CORRUPT
	return OK


func commit() -> bool:
	if _offer.is_empty():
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
	for pack: Dictionary in _packs(_offer):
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
		if not _has_pack(pack):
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
	return _local_path(pack)


func _local_path(pack: Dictionary) -> String:
	return _directory.path_join("%s.pck" % String(pack["sha256"]))


func _staging_path(pack: Dictionary) -> String:
	return _temporary_path + "-" + String(pack["sha256"])


func _discard_files() -> void:
	for pack: Dictionary in _pending_files:
		var path: String = _staging_path(pack)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	_pending_files.clear()


func _has_pack(pack: Dictionary) -> bool:
	var path: String = _pack_path(pack)
	if path == EMBEDDED_BASE:
		return int(pack["size"]) == int(_config["baseSize"])
	return _has_header(pack, path)


func _has_header(pack: Dictionary, path: String) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	return file != null and file.get_length() == int(pack["size"]) and ContentPatchUtils.is_game_pack(file)


func _matches_file(pack: Dictionary, path: String, verified: int, total: int) -> bool:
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
			bytes_received.emit(verified + file.get_position(), total)
			await get_tree().process_frame
			yield_at = Time.get_ticks_usec() + VERIFY_FRAME_BUDGET_USEC
	return file.get_length() == size and digest.finish().hex_encode() == pack["sha256"]
