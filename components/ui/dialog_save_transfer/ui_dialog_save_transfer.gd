class_name SaveTransferDialog extends BaseDialog

# --- @onready ---

@onready var export_button: Button = %ExportButton
@onready var import_button: Button = %ImportButton
@onready var back_button: Button = %BackButton
@onready var file_dialog: FileDialog = %FileDialog
@onready var description: Label = %Description
@onready var actions: HBoxContainer = %Actions
@onready var preview: VBoxContainer = %Preview
@onready var import_warning: UIAlert = %ImportWarning
@onready var feedback: UIAlert = %Feedback
@onready var confirm_button: Button = %ConfirmButton
@onready var cancel_button: Button = %CancelButton

# --- State ---

var _pending: Dictionary = {}
var _exporting: bool = false
var _imported: bool = false

# --- Lifecycle ---

func _ready() -> void:
	var documents: String = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if not documents.is_empty():
		file_dialog.current_dir = documents
	export_button.pressed.connect(_on_export_pressed)
	import_button.pressed.connect(_on_import_pressed)
	back_button.pressed.connect(_on_back_pressed)
	confirm_button.pressed.connect(_on_confirm_pressed)
	cancel_button.pressed.connect(_on_cancel_pressed)
	file_dialog.file_selected.connect(_on_file_selected)
	SB.save_export_completed.connect(_on_export_completed)
	SB.save_import_previewed.connect(_on_import_previewed)
	SB.save_import_completed.connect(_on_import_completed)
	import_warning.configure(UIAlert.Kind.WARNING, "Заменить прогресс всех языков?",
		"Файл содержит все языковые прохождения. Чтобы оставить текущие, сначала сохраните их копию.")
	export_button.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		if preview.visible:
			_on_cancel_pressed()
		else:
			_on_back_pressed()

# --- Handlers ---

func _on_export_pressed() -> void:
	_on_cancel_pressed()
	_exporting = true
	file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	file_dialog.title = "Сохранить прогресс в файл"
	file_dialog.current_file = "panda-save-%s.json" % Time.get_date_string_from_system()
	file_dialog.popup_centered_ratio(0.85)


func _on_import_pressed() -> void:
	_on_cancel_pressed()
	_exporting = false
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.title = "Выбрать сохранение"
	file_dialog.current_file = ""
	file_dialog.popup_centered_ratio(0.85)


func _on_file_selected(path: String) -> void:
	if _exporting:
		SB.save_export_requested.emit(path)
	else:
		SB.save_import_preview_requested.emit(path)


func _on_export_completed(error: String) -> void:
	if error.is_empty():
		feedback.configure(UIAlert.Kind.SUCCESS, "Прогресс сохранён в файл")
	else:
		feedback.configure(UIAlert.Kind.ERROR, "Не удалось сохранить файл", error)
	export_button.grab_focus()


func _on_import_previewed(result: Dictionary) -> void:
	_pending = {}
	preview.hide()
	if not result.error.is_empty():
		feedback.configure(UIAlert.Kind.ERROR, "Не удалось загрузить сохранение", result.error)
		import_button.grab_focus()
		return
	_pending = result.data.duplicate(true)
	feedback.hide()
	actions.hide()
	preview.show()
	cancel_button.grab_focus()


func _on_confirm_pressed() -> void:
	if not _pending.is_empty():
		SB.save_import_requested.emit(_pending.duplicate(true))


func _on_cancel_pressed() -> void:
	_pending = {}
	preview.hide()
	feedback.hide()
	actions.show()
	import_button.grab_focus()


func _on_import_completed(error: String) -> void:
	if error.is_empty():
		_imported = true
		_pending = {}
		preview.hide()
		actions.hide()
		description.hide()
		feedback.configure(UIAlert.Kind.SUCCESS, "Прогресс загружен")
		back_button.text = "На карту"
		back_button.grab_focus()
	else:
		feedback.configure(UIAlert.Kind.ERROR, "Не удалось загрузить прогресс", error)


func _on_back_pressed() -> void:
	close_dialog({"imported": true} if _imported else {"back": true})
