extends SceneTree

# --- Lifecycle ---


func _initialize() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.size() < 2:
		_fail("Pass the APK path and output resource ZIP path.")
		return
	var apk: ZIPReader = ZIPReader.new()
	var error: Error = apk.open(arguments[0])
	if error != OK:
		_fail("Cannot open APK: " + error_string(error))
		return
	var pack: ZIPPacker = ZIPPacker.new()
	error = pack.open(arguments[1])
	if error != OK:
		apk.close()
		_fail("Cannot create exported resource pack: " + error_string(error))
		return
	var count: int = 0
	for path: String in apk.get_files():
		if not path.begins_with("assets/") or path.ends_with("/"):
			continue
		error = pack.start_file(path.trim_prefix("assets/"))
		if error == OK:
			error = pack.write_file(apk.read_file(path))
		if error == OK:
			error = pack.close_file()
		if error != OK:
			pack.close()
			apk.close()
			_fail("Cannot copy exported resource: " + path)
			return
		count += 1
	error = pack.close()
	apk.close()
	if error != OK or count == 0:
		_fail("APK contains no readable game resources.")
		return
	print("Prepared %d resources from the actual APK for startup checks." % count)
	quit()


# --- Private ---

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
