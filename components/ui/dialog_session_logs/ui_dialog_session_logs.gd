class_name SessionLogsDialog extends BaseDialog

# --- @onready ---

@onready var log_choices: OptionButton = %LogChoices
@onready var empty_state: Label = %EmptyState
@onready var feedback: UIAlert = %Feedback
@onready var back_button: Button = %BackButton
@onready var export_button: Button = %ExportButton

# --- State ---

var _paths: PackedStringArray
var _current_log: String

# --- Lifecycle ---

func _ready() -> void:
	_current_log = ProjectSettings.get_setting(SessionLogFiles.LOG_PATH_SETTING)
	_paths = SessionLogFiles.available(_current_log)
	for path: String in _paths:
		if path == _current_log:
			log_choices.add_item("Текущий запуск")
		else:
			log_choices.add_item(_archive_timestamp(path).replace("T", ", ").replace(".", ":"))
	log_choices.visible = not _paths.is_empty()
	export_button.visible = not _paths.is_empty()
	empty_state.visible = _paths.is_empty()
	log_choices.item_selected.connect(_on_log_selected)
	back_button.pressed.connect(_on_back_pressed)
	export_button.pressed.connect(_on_export_pressed)
	if _paths.is_empty():
		back_button.grab_focus()
	else:
		log_choices.select(0)
		export_button.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		accept_event()
		_on_back_pressed()

# --- Handlers ---

func _on_log_selected(_index: int) -> void:
	feedback.hide()


func _on_back_pressed() -> void:
	if not back_button.disabled:
		close_dialog({"back": true})


func _on_export_pressed() -> void:
	feedback.hide()
	if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		if Engine.is_embedded_in_editor() and OS.has_feature("macos"):
			feedback.configure(UIAlert.Kind.ERROR, "Экспорт недоступен во встроенном окне",
				"На вкладке Game отключите «Embed Game on Next Play» и запустите игру заново.")
		else:
			feedback.configure(UIAlert.Kind.ERROR, "Системное окно сохранения недоступно")
		return
	var source: String = _paths[log_choices.selected]
	var stamp: String = Time.get_datetime_string_from_system() if source == _current_log else _archive_timestamp(source)
	var filename: String = "panda-%s.log" % stamp.replace(":", "-").replace(".", "-")
	log_choices.disabled = true
	back_button.disabled = true
	export_button.disabled = true
	var error: Error = DisplayServer.file_dialog_show("Сохранить лог", OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS),
		filename, false, DisplayServer.FILE_DIALOG_MODE_SAVE_FILE, ["*.log;Текстовые логи;text/plain"],
		_on_destination_selected.bind(source), get_window().get_window_id())
	if error != OK:
		_enable_actions()
		feedback.configure(UIAlert.Kind.ERROR, "Не удалось открыть системное окно сохранения")


func _on_destination_selected(accepted: bool, paths: PackedStringArray, _filter: int, source: String) -> void:
	_enable_actions()
	if not accepted:
		return
	assert(paths.size() == 1, "The native save dialog must return one destination on confirmation.")
	var error: Error = SessionLogFiles.export_log(source, paths[0])
	if error == OK:
		feedback.configure(UIAlert.Kind.SUCCESS, "Лог сохранён")
	else:
		Log.log_warn("SessionLogs", "Could not export log: %s" % error_string(error))
		feedback.configure(UIAlert.Kind.ERROR, "Не удалось сохранить лог",
			"Выберите другой запуск или другое место для файла.")

# --- Private ---

func _enable_actions() -> void:
	log_choices.disabled = false
	back_button.disabled = false
	export_button.disabled = false
	export_button.grab_focus()


func _archive_timestamp(path: String) -> String:
	var prefix: String = _current_log.get_file().get_basename()
	return path.get_file().get_basename().trim_prefix(prefix)
