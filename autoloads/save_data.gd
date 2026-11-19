extends Node

# --- Constants ---

const SAVE_PATH: String = "user://campaign_progress.json"

# --- State ---

var enabled: bool = true
var save_path: String = SAVE_PATH
var music_volume: float = 1.0
var sfx_volume: float = 1.0
var _settings: ConfigFile = ConfigFile.new()
var _loaded_from_backup: bool = false

# --- Lifecycle ---

func _ready() -> void:
	enabled = not OS.get_cmdline_user_args().has("--test-profile")
	if enabled:
		_settings.load("user://settings.cfg")
		music_volume = clampf(float(_settings.get_value("audio", "music_volume", 1.0)), 0.0, 1.0)
		sfx_volume = clampf(float(_settings.get_value("audio", "sfx_volume", 1.0)), 0.0, 1.0)

# --- Public ---

func save_audio(music: float, sfx: float) -> void:
	music_volume = clampf(music, 0.0, 1.0)
	sfx_volume = clampf(sfx, 0.0, 1.0)
	if enabled:
		_settings.set_value("audio", "music_volume", music_volume)
		_settings.set_value("audio", "sfx_volume", sfx_volume)
		_settings.save("user://settings.cfg")

func load_data() -> Dictionary:
	_loaded_from_backup = false
	if not enabled:
		return {}
	var data: Dictionary = ProfileUtils.read_json(save_path)
	if not data.is_empty():
		return data
	_loaded_from_backup = true
	return ProfileUtils.read_json(save_path + ".bak")


func save_data(data: Dictionary) -> Error:
	if not enabled:
		return OK
	var temporary: String = save_path + ".tmp"
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return _failed(FileAccess.get_open_error())
	file.store_string(JSON.stringify(data, "\t"))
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

# --- Private ---

func _failed(error: Error) -> Error:
	Log.log_warn(name, "Cannot save progress: %s" % error_string(error))
	SB.save_failed.emit(error_string(error))
	return error
