class_name GameSaveData extends Node

# --- Constants ---

const SAVE_PATH: String = "user://campaign_progress.json"
const SETTINGS_PATH: String = "user://settings.cfg"
const MAX_SAVE_BYTES: int = SaveUtils.MAX_FILE_BYTES
const BACKUP_INTERVAL_MS: int = 10 * 60 * 1000
const BACKUP_DIRECTORY: String = "backups"

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus

# --- State ---

var enabled: bool = true
var save_path: String = SAVE_PATH
var music_volume: float = db_to_linear(-6.0)
var sfx_volume: float = db_to_linear(-12.0)
var voice_volume: float = 1.0
var _settings: ConfigFile = ConfigFile.new()
var _recovery_path: String = ""
var _recovery_source: String = ""
var _blocked_path: String = ""
var _checkpoint_path: String = ""
var _checkpoint_at: int = 0

# --- Lifecycle ---

func _ready() -> void:
	enabled = not OS.get_cmdline_user_args().has("--test-profile")
	if enabled:
		_settings.load(SETTINGS_PATH)
		music_volume = clampf(float(_settings.get_value("audio", "music_volume", music_volume)), 0.0, 1.0)
		sfx_volume = clampf(float(_settings.get_value("audio", "sfx_volume", sfx_volume)), 0.0, 1.0)
		voice_volume = clampf(float(_settings.get_value("audio", "voice_volume", voice_volume)), 0.0, 1.0)

# --- Public ---

func save_audio(music: float, sfx: float, voice: float) -> void:
	music_volume = clampf(music, 0.0, 1.0)
	sfx_volume = clampf(sfx, 0.0, 1.0)
	voice_volume = clampf(voice, 0.0, 1.0)
	if enabled:
		_settings.set_value("audio", "music_volume", music_volume)
		_settings.set_value("audio", "sfx_volume", sfx_volume)
		_settings.set_value("audio", "voice_volume", voice_volume)
		_settings.save(SETTINGS_PATH)


func load_data(campaign_id: String = "") -> Dictionary:
	if not enabled:
		return {}
	_recovery_path = ""
	_recovery_source = ""
	_blocked_path = ""
	var data: Dictionary = _read_campaign_file(save_path, campaign_id)
	if not data.is_empty():
		return data
	var candidates: Array[String] = [save_path + ".bak"]
	var archive: Array[String] = _archive_paths()
	for path: String in archive:
		if path.get_extension() == "json":
			candidates.append(path)
	candidates.append(save_path + ".tmp")
	for path: String in candidates:
		data = _read_campaign_file(path, campaign_id)
		if not data.is_empty():
			_recovery_path = save_path
			_recovery_source = path
			return data
	if FileAccess.file_exists(save_path) or FileAccess.file_exists(save_path + ".bak") \
			or FileAccess.file_exists(save_path + ".tmp") or not archive.is_empty():
		_recovery_path = save_path
		_blocked_path = save_path
	return {}


func is_write_blocked() -> bool:
	return enabled and _blocked_path == save_path


func backup_paths() -> Array[String]:
	var paths: Array[String] = []
	if enabled:
		for path: String in _archive_paths():
			if path.get_extension() == "json":
				paths.append(path)
	return paths


func backup_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for path: String in backup_paths():
		var filename: String = path.get_file().trim_prefix(save_path.get_file() + "_")
		var local_date: String = filename.get_slice("_", 2)
		entries.append({"path": path, "date": local_date})
	return entries


func read_progress_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		Log.log_warn(name, "Cannot open save file: %s" % path)
		return {}
	if file.get_length() > MAX_SAVE_BYTES:
		file.close()
		Log.log_warn(name, "Save file is too large: %s" % path)
		return {}
	var text: String = file.get_as_text()
	var error: Error = file.get_error()
	file.close()
	if error != OK and error != ERR_FILE_EOF:
		Log.log_warn(name, "Cannot read save file: %s" % path)
		return {}
	var parsed: JSON = JSON.new()
	if parsed.parse(text) != OK or not parsed.data is Dictionary:
		Log.log_warn(name, "Invalid save file: %s" % path)
		return {}
	if not SaveMigration.is_supported_save(parsed.data):
		Log.log_warn(name, "Unsupported save version or invalid sections: %s" % path)
		return {}
	return parsed.data


func save_data(data: Dictionary) -> Error:
	if is_write_blocked():
		SB.save_failed.emit(error_string(ERR_FILE_CORRUPT))
		return ERR_FILE_CORRUPT
	return _write_progress(data, false)


func import_progress(data: Dictionary) -> Error:
	return _write_progress(data, true)


func replace_progress(data: Dictionary) -> Error:
	if is_write_blocked():
		return ERR_FILE_CORRUPT
	var error: Error = _write_progress(data, true)
	if error != OK or not enabled:
		return error
	# Explicit editor reset still starts a fresh rolling backup; its previous state is archived.
	error = _copy_atomically(save_path, save_path + ".bak")
	return _failed(error) if error != OK else OK


func read_import(path: String) -> Dictionary:
	var result: Dictionary = {"data": {}, "error": "", "source_version": 0}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		result.error = "Не удалось открыть файл. Выберите его заново и проверьте доступ."
		return result
	if file.get_length() > MAX_SAVE_BYTES:
		file.close()
		result.error = "Файл слишком большой. Максимум — 4 МБ."
		return result
	var text: String = file.get_as_text()
	var error: Error = file.get_error()
	file.close()
	if error != OK and error != ERR_FILE_EOF:
		result.error = "Не удалось прочитать файл. Выберите другую копию сохранения."
		return result
	return SaveUtils.parse_json(text)


func export_data(path: String, data: Dictionary) -> Error:
	# Android SAF grants access to a document URI, not its folder: write it directly.
	if path.begins_with("content://"):
		var document: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		if document == null:
			return FileAccess.get_open_error()
		var document_written: bool = document.store_string(SaveUtils.export_json(data))
		document.flush()
		var document_error: Error = document.get_error()
		document.close()
		return document_error if document_written else ERR_FILE_CANT_WRITE
	if path.get_extension().to_lower() != "json":
		return ERR_FILE_BAD_PATH
	var destination: String = ProjectSettings.globalize_path(path).simplify_path()
	var primary: String = ProjectSettings.globalize_path(save_path).simplify_path()
	var archive: String = ProjectSettings.globalize_path(_backup_directory()).simplify_path()
	if destination in [primary, primary + ".bak", primary + ".bak.copy", primary + ".tmp"] \
			or destination.begins_with(archive + "/"):
		return ERR_INVALID_PARAMETER
	var temporary: String = path + ".%d.tmp" % Time.get_ticks_usec()
	if FileAccess.file_exists(temporary):
		return ERR_ALREADY_EXISTS
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored: bool = file.store_string(SaveUtils.export_json(data))
	file.flush()
	var error: Error = file.get_error()
	file.close()
	if not stored:
		error = ERR_FILE_CANT_WRITE
	if error == OK:
		error = DirAccess.rename_absolute(temporary, path)
	if error != OK:
		DirAccess.remove_absolute(temporary)
	return error

# --- Private ---

func _write_progress(data: Dictionary, force_checkpoint: bool) -> Error:
	if not enabled:
		return OK
	var bytes: PackedByteArray = SaveUtils.export_json(data).to_utf8_buffer()
	if bytes.size() > MAX_SAVE_BYTES:
		return _failed(ERR_PARAMETER_RANGE_ERROR)
	var recovery: bool = _recovery_path == save_path
	var temporary: String = save_path + ".tmp"
	var error: Error = _archive(temporary, "pending", "json" if _recovery_source == temporary else "preserved")
	if error != OK:
		return _failed(error)
	var has_primary: bool = FileAccess.file_exists(save_path)
	var now: int = Time.get_ticks_msec()
	if recovery:
		error = _archive(save_path, "original", "preserved")
		if error == OK:
			error = _archive(save_path + ".bak", "previous",
				"json" if _recovery_source == save_path + ".bak" else "preserved")
	elif has_primary and (force_checkpoint or _checkpoint_path != save_path \
			or now - _checkpoint_at >= BACKUP_INTERVAL_MS):
		error = _archive(save_path, "checkpoint", "json")
		if error == OK:
			_checkpoint_path = save_path
			_checkpoint_at = now
	if error != OK:
		return _failed(error)
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return _failed(FileAccess.get_open_error())
	var stored: bool = file.store_buffer(bytes)
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if not stored or write_error != OK:
		return _failed(write_error if write_error != OK else ERR_FILE_CANT_WRITE)
	if has_primary and not recovery:
		error = _copy_atomically(save_path, save_path + ".bak")
	if error == OK:
		error = DirAccess.rename_absolute(temporary, save_path)
	if error != OK:
		return _failed(error)
	_recovery_path = ""
	_recovery_source = ""
	_blocked_path = ""
	return OK


func _read_campaign_file(path: String, campaign_id: String) -> Dictionary:
	var data: Dictionary = read_progress_file(path)
	if data.is_empty() or campaign_id.is_empty():
		return data
	var profiles: Array[Dictionary] = [data]
	for profile: Dictionary in SaveUtils.dictionary(data.get("language_profiles")).values():
		profiles.append(profile)
	for profile: Dictionary in profiles:
		if profile.campaign.get("id", campaign_id) != campaign_id:
			Log.log_warn(name, "Saved campaign id does not match the loaded campaign: %s" % path)
			return {}
	return data


func _archive(source: String, label: String, extension: String) -> Error:
	if not FileAccess.file_exists(source):
		return OK
	var directory: String = _backup_directory()
	var error: Error = DirAccess.make_dir_recursive_absolute(directory)
	if error != OK:
		return error
	var unix_time: float = Time.get_unix_time_from_system()
	var timestamp: String = Time.get_datetime_string_from_unix_time(int(unix_time)).replace(":", "-")
	var microsecond: int = int(fmod(unix_time, 1.0) * 1000000.0)
	var local_date: String = Time.get_datetime_string_from_system().replace(":", "-")
	var filename: String = "%s_%s_%06d_%s_%d_%016d_%s.%s" % [
		save_path.get_file(), timestamp, microsecond, local_date, OS.get_process_id(), Time.get_ticks_usec(), label, extension]
	var destination: String = directory.path_join(filename)
	if FileAccess.file_exists(destination):
		return ERR_ALREADY_EXISTS
	return _copy_atomically(source, destination)


func _backup_directory() -> String:
	return save_path.get_base_dir().path_join(BACKUP_DIRECTORY)


func _archive_paths() -> Array[String]:
	var paths: Array[String] = []
	var directory: String = _backup_directory()
	if not DirAccess.dir_exists_absolute(directory):
		return paths
	var files: PackedStringArray = DirAccess.get_files_at(directory)
	files.reverse()
	for file: String in files:
		if file.begins_with(save_path.get_file() + "_"):
			paths.append(directory.path_join(file))
	return paths


func _copy_atomically(source: String, destination: String) -> Error:
	var staging: String = destination + ".copy"
	var error: Error = DirAccess.copy_absolute(source, staging)
	if error == OK:
		error = DirAccess.rename_absolute(staging, destination)
	return error


func _failed(error: Error) -> Error:
	Log.log_warn(name, "Cannot save progress: %s" % error_string(error))
	SB.save_failed.emit(error_string(error))
	return error
