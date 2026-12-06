extends Node

# --- Constants ---

const SAVE_PATH: String = "user://campaign_progress.json"
const SETTINGS_PATH: String = "user://settings.cfg"
const MAX_SAVE_BYTES: int = SaveUtils.MAX_FILE_BYTES

# --- State ---

var enabled: bool = true
var save_path: String = SAVE_PATH
var music_volume: float = db_to_linear(-6.0)
var sfx_volume: float = db_to_linear(-12.0)
var voice_volume: float = 1.0
var _settings: ConfigFile = ConfigFile.new()
var _loaded_from_backup: bool = false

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


func load_data() -> Dictionary:
	_loaded_from_backup = false
	if not enabled:
		return {}
	var data: Dictionary = read_progress_file(save_path)
	if not data.is_empty():
		return data
	_loaded_from_backup = true
	return read_progress_file(save_path + ".bak")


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
	if not enabled:
		return OK
	var temporary: String = save_path + ".tmp"
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return _failed(FileAccess.get_open_error())
	file.store_string(SaveUtils.export_json(data))
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK:
		return _failed(write_error)
	# Until a recovered primary is successfully replaced, the backup is the only
	# readable source. A failed migration must not expose it to the corrupt file.
	if not _loaded_from_backup and FileAccess.file_exists(save_path):
		var backup_error: Error = DirAccess.copy_absolute(save_path, save_path + ".bak")
		if backup_error != OK:
			return _failed(backup_error)
	var error: Error = DirAccess.rename_absolute(temporary, save_path)
	if error != OK:
		return _failed(error)
	_loaded_from_backup = false
	return OK


func replace_progress(data: Dictionary) -> Error:
	# A deliberate reset must not resurrect the old progress through the backup.
	var error: Error = save_data(data)
	if error != OK or not enabled:
		return error
	error = DirAccess.copy_absolute(save_path, save_path + ".bak")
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
		var stored: bool = document.store_string(SaveUtils.export_json(data))
		document.flush()
		var document_error: Error = document.get_error()
		document.close()
		return document_error if stored else ERR_FILE_CANT_WRITE
	if path.get_extension().to_lower() != "json":
		return ERR_FILE_BAD_PATH
	var destination: String = ProjectSettings.globalize_path(path).simplify_path()
	var primary: String = ProjectSettings.globalize_path(save_path).simplify_path()
	if destination == primary or destination == primary + ".bak" or destination == primary + ".tmp":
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

func _failed(error: Error) -> Error:
	Log.log_warn(name, "Cannot save progress: %s" % error_string(error))
	SB.save_failed.emit(error_string(error))
	return error
