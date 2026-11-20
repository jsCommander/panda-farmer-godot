extends SceneTree

# --- State ---

var _settings_text: String


# --- Lifecycle ---

func _initialize() -> void:
	# Do not combine --editor and --script: Godot 4.7 leaks an unused SceneTree.
	# Change only the Android preference lines, preserving all other editor settings.
	var folder: String = "Godot" if OS.get_name() in ["macOS", "Windows"] else "godot"
	var config_dir: String = OS.get_config_dir().path_join(folder)
	var version: Dictionary = Engine.get_version_info()
	var settings_path: String = OS.get_environment("GODOT_EDITOR_SETTINGS_FILE")
	if settings_path.is_empty():
		settings_path = config_dir.path_join("editor_settings-%d.%d.tres" % [version.major, version.minor])
	_settings_text = "[gd_resource type=\"EditorSettings\" format=3]\n\n[resource]\n"
	if FileAccess.file_exists(settings_path):
		_settings_text = FileAccess.get_file_as_string(settings_path)
	if not _settings_text.contains("[resource]\n"):
		_fail("Cannot read Godot editor settings: " + settings_path)
		return
	for pair: Array in [["JAVA_HOME", "export/android/java_sdk_path"], ["ANDROID_HOME", "export/android/android_sdk_path"]]:
		var path: String = OS.get_environment(pair[0])
		if not path.is_empty():
			_set_setting(pair[1], path)
	var java_home: String = _setting("export/android/java_sdk_path")
	var sdk_home: String = _setting("export/android/android_sdk_path")
	if not FileAccess.file_exists(java_home.path_join("bin/keytool")):
		_fail("JDK not found. Install JDK 17 and set JAVA_HOME to its home directory.")
		return
	if not FileAccess.file_exists(sdk_home.path_join("platform-tools/adb")):
		_fail("Android SDK not found. Install platform-tools/build-tools and set ANDROID_HOME.")
		return
	var environment_keystore: String = OS.get_environment("GODOT_ANDROID_KEYSTORE_DEBUG_PATH")
	var keystore: String = environment_keystore if not environment_keystore.is_empty() else _setting("export/android/debug_keystore", config_dir.path_join("keystores/debug.keystore"))
	if not environment_keystore.is_empty() and (not FileAccess.file_exists(keystore) or OS.get_environment("GODOT_ANDROID_KEYSTORE_DEBUG_USER").is_empty() or OS.get_environment("GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD").is_empty()):
		_fail("Set the existing debug-keystore path, user and password in GODOT_ANDROID_KEYSTORE_DEBUG_* environment variables.")
		return
	if environment_keystore.is_empty() and not FileAccess.file_exists(keystore):
		DirAccess.make_dir_recursive_absolute(keystore.get_base_dir())
		var output: Array = []
		var result: int = OS.execute(java_home.path_join("bin/keytool"), [
			"-genkeypair", "-keystore", keystore, "-storepass", "android",
			"-alias", "androiddebugkey", "-keypass", "android", "-keyalg", "RSA",
			"-keysize", "2048", "-validity", "10000",
			"-dname", "CN=Android Debug,O=Android,C=US",
		], output, true)
		if result != 0:
			_fail("Cannot create debug keystore: " + "\n".join(output))
			return
		_set_setting("export/android/debug_keystore_user", "androiddebugkey")
		_set_setting("export/android/debug_keystore_pass", "android")
	if environment_keystore.is_empty():
		_set_setting("export/android/debug_keystore", keystore)
	DirAccess.make_dir_recursive_absolute(settings_path.get_base_dir())
	var temporary: String = settings_path + ".android-build.tmp"
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		_fail("Cannot write Godot editor settings: " + error_string(FileAccess.get_open_error()))
		return
	file.store_string(_settings_text)
	file.flush()
	var save_error: Error = file.get_error()
	file.close()
	if save_error == OK:
		save_error = DirAccess.rename_absolute(temporary, settings_path)
	if save_error != OK:
		_fail("Cannot save Godot editor settings: " + error_string(save_error))
		return
	print("Java SDK: " + java_home)
	print("Android SDK: " + sdk_home)
	quit()


# --- Private ---

func _setting(key: String, fallback: String = "") -> String:
	for line: String in _settings_text.split("\n"):
		if line.begins_with(key + " = "):
			var value: Variant = str_to_var(line.trim_prefix(key + " = "))
			return value if value is String and not value.is_empty() else fallback
	return fallback


func _set_setting(key: String, value: String) -> void:
	var lines: PackedStringArray = _settings_text.split("\n")
	var replacement: String = key + " = " + var_to_str(value)
	for index: int in lines.size():
		if lines[index].begins_with(key + " = "):
			lines[index] = replacement
			_settings_text = "\n".join(lines)
			return
	_settings_text = _settings_text.replace("[resource]\n", "[resource]\n" + replacement + "\n")


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
