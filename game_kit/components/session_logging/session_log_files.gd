class_name SessionLogFiles extends RefCounted

# --- Constants ---

const LOG_PATH_SETTING: String = "debug/file_logging/log_path"
const COPY_BLOCK_BYTES: int = 64 * 1024

# --- Public ---

static func available(current_log: String) -> PackedStringArray:
	var directory: String = current_log.get_base_dir()
	if not DirAccess.dir_exists_absolute(directory):
		return PackedStringArray()
	var paths: PackedStringArray = []
	var live_name: String = current_log.get_file()
	var archives: PackedStringArray = DirAccess.get_files_at(directory)
	archives.reverse()
	if FileAccess.file_exists(current_log):
		paths.append(current_log)
	for filename: String in archives:
		if filename != live_name and filename.begins_with(live_name.get_basename()) \
				and filename.get_extension() == live_name.get_extension():
			paths.append(directory.path_join(filename))
	return paths


static func export_log(source: String, destination: String) -> Error:
	# Android's picker grants write access to one document, not its parent directory.
	if destination.begins_with("content://"):
		return _copy_snapshot(source, destination)
	var target: String = ProjectSettings.globalize_path(destination).simplify_path()
	var source_directory: String = ProjectSettings.globalize_path(source.get_base_dir()).simplify_path()
	if target.begins_with(source_directory + "/") or target.get_extension().to_lower() != "log":
		return ERR_FILE_BAD_PATH
	var staging: String = "%s.%d.%d.tmp" % [target, OS.get_process_id(), Time.get_ticks_usec()]
	var error: Error = _copy_snapshot(source, staging)
	if error == OK:
		error = DirAccess.rename_absolute(staging, target)
	if error != OK and FileAccess.file_exists(staging):
		DirAccess.remove_absolute(staging)
	return error

# --- Private ---

static func _copy_snapshot(source: String, destination: String) -> Error:
	var input: FileAccess = FileAccess.open(source, FileAccess.READ)
	if input == null:
		return FileAccess.get_open_error()
	var remaining: int = input.get_length()
	var output: FileAccess = FileAccess.open(destination, FileAccess.WRITE)
	if output == null:
		return FileAccess.get_open_error()
	while remaining > 0:
		var count: int = mini(remaining, COPY_BLOCK_BYTES)
		var bytes: PackedByteArray = input.get_buffer(count)
		if bytes.size() != count:
			return ERR_FILE_CANT_READ
		if not output.store_buffer(bytes):
			return ERR_FILE_CANT_WRITE
		remaining -= count
	output.flush()
	return output.get_error()
