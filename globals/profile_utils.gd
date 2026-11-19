class_name ProfileUtils extends RefCounted

# --- Constants ---

const SAVE_VERSION: int = 5
# One pre-release reset; compatible future versions keep this floor at V5.
const MIN_SAVE_VERSION: int = 5


# --- Public ---

static func safe_int(value: Variant, fallback: int, minimum: int, maximum: int) -> int:
	if value is int:
		return clampi(value, minimum, maximum)
	if value is float and is_finite(value):
		return int(clampf(value, minimum, maximum))
	return fallback


static func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parser: JSON = JSON.new()
	var error: Error = parser.parse(file.get_as_text())
	var result: Variant = parser.data
	if error != OK or not result is Dictionary:
		Log.log_warn("SaveData", "Invalid save file: %s" % path)
		return {}
	var version: Variant = result.get("version")
	if not (version is int or version is float) or version < 1 or version > SAVE_VERSION or version != int(version):
		Log.log_warn("SaveData", "Unsupported save version: %s" % path)
		return {}
	if version < MIN_SAVE_VERSION:
		Log.log_info("SaveData", "Discarding pre-release V%d progress: %s" % [int(version), path])
		return {}
	return result
