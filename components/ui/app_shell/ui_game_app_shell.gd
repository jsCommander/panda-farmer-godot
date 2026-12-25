class_name GameAppShell extends BaseAppShell

# --- Constants ---

const CONTENT_CONFIG: String = "res://panda-content.json"
const GAME_STARTUP: String = "res://components/startup/game_startup.gd"

const EMBEDDED_BASE: String = "res://panda-base.bin"
const MANIFEST_LIMIT: int = 32768
const MANIFEST_TIMEOUT_SECONDS: float = 15.0
const CACHE_MANIFEST: String = "current.json"
const CHECK_INTERVAL_SECONDS: int = 3600
const CHECK_MARKER: String = "last-check"

# --- Exports ---

@export var logs_open_by_default: bool = false
@export var cache_path: String = "user://content"

# --- @onready ---

@onready var log_view: BaseStartupLogView = %LogView
@onready var startup_alert: UIAlert = %StartupAlert
@onready var progress_view: StartupProgressView = %ProgressView

# --- State ---

var _config: Dictionary = {}
var _releases_url: String
var _directory: String
var _cached: Dictionary = {}
var _offer: Dictionary = {}
var _missing: Array[Dictionary] = []
var _temporary_path: String
var _offered_index: String
var _pending_files: Array[Dictionary] = []
var _embedded_path: String = EMBEDDED_BASE
var _skip_update: bool = false
var _rollback_path: String
var _game_startup: RefCounted

# --- Lifecycle ---

func _ready() -> void:
	progress_changed.connect(progress_view.present_progress)
	log_added.connect(_on_log_added)
	startup_failed.connect(_on_startup_failed)
	startup_completed.connect(_on_startup_completed)
	if FileAccess.file_exists(CONTENT_CONFIG):
		var parsed: Variant = read_json(CONTENT_CONFIG)
		assert(parsed is Dictionary, "The AppShell build must include valid content settings.")
		_config = parsed
		bytes_received.connect(_on_bytes_received)
		_configure_update()
	if logs_open_by_default:
		show_logs()
	await start()


func _exit_tree() -> void:
	super._exit_tree()
	_discard_files()

# --- Handlers ---

func _on_bytes_received(received: int, total: int) -> void:
	report_progress(float(received), float(total), "%s из %s" % [_size_text(received), _size_text(total)])


func _on_log_added(entry: StartupLogEntry) -> void:
	if log_view.visible:
		log_view.append_entry(entry)


func _on_startup_completed() -> void:
	if not _commit():
		write_log("Не удалось сохранить выбор версии игры.")
	write_log("Игра готова.")


func _on_startup_failed(_step_id: StringName, error: Error) -> void:
	if not _offer.is_empty() and _request_rollback():
		startup_alert.configure(UIAlert.Kind.ERROR, "Не удалось запустить обновление.",
			"Откройте игру заново, чтобы вернуться к прошлой версии.")
	else:
		startup_alert.configure(UIAlert.Kind.ERROR, "Не удалось открыть игру.",
			"Установите игру заново из того же источника.")
	progress_view.show_action("Запуск остановлен", "Закрыть игру")
	await progress_view.retry_requested
	get_tree().quit(error)

# --- Public ---

func startup_steps() -> Array[StartupStep]:
	var plan: Array[StartupStep] = []
	if not _config.is_empty():
		plan.assign([
			StartupStep.new(&"check", "Проверяем обновления…", _install.bind(_check), _is_configured),
			StartupStep.new(&"download", "Скачиваем обновление…", _install.bind(_download), _needs_download),
			StartupStep.new(&"extract", "Извлекаем игру…", _install.bind(_extract), _needs_extraction),
			StartupStep.new(&"verify", "Проверяем пакеты…", _install.bind(_verify), _needs_verification),
		])
	plan.append(StartupStep.new(&"mount", "Подключаем игру…", _start_game))
	return plan


func show_logs() -> void:
	log_view.replace_entries(log_entries())
	log_view.show()


func hide_logs() -> void:
	log_view.hide()

# --- Private ---

func _install(operation: Callable) -> Error:
	var failure: String = await operation.call()
	if failure.is_empty():
		return OK
	write_log(failure, StartupLogEntry.Level.WARNING)
	_use_installed()
	var reason: String = "Не удалось проверить обновления." if operation == _check else failure
	var version: String = "Запускаем встроенную версию." if _cached.is_empty() else "Запускаем установленную версию."
	startup_alert.configure(UIAlert.Kind.WARNING, reason, version)
	return OK


func _start_game() -> Error:
	await get_tree().process_frame
	if not _config.is_empty():
		var error: Error = _mount()
		if error != OK:
			return error
	var script: Script = load(GAME_STARTUP) as Script
	if script == null:
		return ERR_CANT_OPEN
	_game_startup = script.new()
	var game_steps: Array[StartupStep] = _game_startup.call(&"startup_steps", self)
	append_startup_steps(game_steps)
	return OK


func _size_text(bytes: int) -> String:
	if bytes >= 1024 * 1024:
		return "%.1f МБ" % (float(bytes) / (1024.0 * 1024.0))
	return "%d КБ" % roundi(float(bytes) / 1024.0)


func _configure_update() -> void:
	if OS.get_cmdline_user_args().has("--test-profile") and cache_path.begins_with("user://"):
		return
	var channel: String = _config["channel"]
	assert(channel.is_valid_filename(), "The content channel must be a filename.")
	_releases_url = _config["releasesUrl"]
	assert(_allowed_url(_releases_url), "Invalid GitHub Releases URL.")
	_directory = ProjectSettings.globalize_path(cache_path.path_join(channel))
	_temporary_path = _directory.path_join("download-%d.tmp" % OS.get_process_id())
	_rollback_path = _directory.path_join("use-installed")
	_skip_update = FileAccess.file_exists(_rollback_path)
	if _skip_update:
		DirAccess.remove_absolute(_rollback_path)
		write_log("После отката запускаем локальную версию без проверки обновлений.")
	else:
		var last_check: int = FileAccess.get_modified_time(_directory.path_join(CHECK_MARKER))
		var elapsed: int = int(Time.get_unix_time_from_system()) - last_check
		if last_check > 0 and elapsed >= 0 and elapsed < CHECK_INTERVAL_SECONDS:
			_skip_update = true
			write_log("До следующей проверки обновлений: %d с." % (CHECK_INTERVAL_SECONDS - elapsed))
	_cached = _read_cache()
	if OS.has_feature("android"):
		write_log("APK %s" % _config["androidVersion"])
	write_log("%s %s, %s; Godot %s; %s: база r%d, локальная r%d, пропуск обновления=%s" % [
		OS.get_name(), OS.get_version(), OS.get_model_name(), Engine.get_version_info()["string"],
		channel, _config["baseRevision"], _cached.get("revision", _config["baseRevision"]), _skip_update])


func _is_configured() -> bool:
	return not _directory.is_empty() and not _skip_update


func _check() -> String:
	# Record the attempt even when the network is down.
	var marker: FileAccess
	if DirAccess.make_dir_recursive_absolute(_directory) == OK:
		marker = FileAccess.open(_directory.path_join(CHECK_MARKER), FileAccess.WRITE)
	if marker != null:
		marker.close()
	else:
		write_log("Не удалось сохранить время проверки обновлений.", StartupLogEntry.Level.WARNING)
	# GitHub's Latest redirect can still point at the previous release just after publication.
	var index_url: String = "%s/latest/download/latest.json?check=%d" % [
		_releases_url, int(Time.get_unix_time_from_system()),
	]
	if not await download_file(index_url, "", MANIFEST_LIMIT, MANIFEST_TIMEOUT_SECONDS, _allowed_url):
		return "Не удалось проверить обновления."
	_offered_index = response_text()
	_offer = ContentPatchUtils.read_manifest(_offered_index, _config["channel"])
	if _offer.is_empty():
		return "Не удалось подтвердить обновление."
	write_log("Индекс: r%d, база r%d, патч=%s" % [
		_offer["revision"], _offer["base"]["revision"], _offer["patch"] != null])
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


func _needs_download() -> bool:
	return not _missing.is_empty()


func _download() -> String:
	if DirAccess.make_dir_recursive_absolute(_directory) != OK:
		return "Не удалось сохранить обновление."
	var total: int = 0
	for pack: Dictionary in _missing:
		total += int(pack["size"])
	var received: int = 0
	for pack: Dictionary in _missing:
		var destination: String = _staging_path(pack)
		write_log("Пакет: %s" % _asset_url(pack).get_file())
		_pending_files.append(pack)
		if not await download_file(_asset_url(pack), destination, int(pack["size"]), 0.0, _allowed_url, received, total):
			return "Не удалось скачать обновление."
		received += int(pack["size"])
		bytes_received.emit(received, total)
	return ""


func _needs_extraction() -> bool:
	var release: Dictionary = _offer if not _offer.is_empty() else _cached
	if _directory.is_empty() or (not release.is_empty() and _pack_path(release["base"]) != EMBEDDED_BASE):
		return false
	var metadata: Dictionary = {"sha256": _config["baseSha256"], "size": _config["baseSize"]}
	var path: String = _local_path(metadata)
	if _has_header(metadata, path):
		_embedded_path = path
		return false
	return true


func _extract() -> String:
	if DirAccess.make_dir_recursive_absolute(_directory) != OK:
		return "Не удалось создать папку игры."
	var pack: Dictionary = {"sha256": _config["baseSha256"], "size": _config["baseSize"]}
	_pending_files.append(pack)
	if await extract_file(EMBEDDED_BASE, _staging_path(pack)) != OK:
		return "Не удалось извлечь игру."
	return ""


func _needs_verification() -> bool:
	return not _pending_files.is_empty()


func _verify() -> String:
	var total: int = 0
	for pack: Dictionary in _pending_files:
		total += int(pack["size"])
	var verified: int = 0
	for pack: Dictionary in _pending_files:
		var staged: String = _staging_path(pack)
		if not _has_header(pack, staged) or not await verify_file(staged, int(pack["size"]), pack["sha256"], verified, total):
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


func _use_installed() -> void:
	_discard_files()
	_missing.clear()
	_offer.clear()


func _request_rollback() -> bool:
	if DirAccess.make_dir_recursive_absolute(_directory) != OK:
		return false
	var marker: FileAccess = FileAccess.open(_rollback_path, FileAccess.WRITE)
	return marker != null


func _mount() -> Error:
	var release: Dictionary = _offer if not _offer.is_empty() else _cached
	var base_path: String = EMBEDDED_BASE if release.is_empty() else _pack_path(release["base"])
	if base_path == EMBEDDED_BASE:
		base_path = _embedded_path
	if not mount_pack(base_path):
		return ERR_FILE_CORRUPT
	if not release.is_empty() and release["patch"] != null:
		if not mount_pack(_pack_path(release["patch"])):
			return ERR_FILE_CORRUPT
	return OK


func _commit() -> bool:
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


func _asset_url(pack: Dictionary) -> String:
	var is_base: bool = pack["sha256"] == _offer["base"]["sha256"]
	var kind: String = "base" if is_base else "patch"
	var revision: int = int(pack["revision"] if is_base else _offer["revision"])
	return "%s/download/panda-%s-r%d/%s-%s.pck" % [
		_releases_url, _config["channel"], revision, kind, pack["sha256"],
	]


func _allowed_url(url: String) -> bool:
	var local: bool = OS.get_cmdline_user_args().has("--test-profile") and not cache_path.begins_with("user://")
	return ContentPatchUtils.allowed_url(url, local)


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
