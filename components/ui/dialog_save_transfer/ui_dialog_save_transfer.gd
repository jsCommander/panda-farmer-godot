class_name SaveTransferDialog extends BaseDialog

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var export_button: Button = %ExportButton
@onready var import_button: Button = %ImportButton
@onready var back_button: Button = %BackButton
@onready var file_dialog: FileDialog = %FileDialog
@onready var title: Label = %Title
@onready var description: Label = %Description
@onready var footer: HBoxContainer = %Footer
@onready var backups: VBoxContainer = %Backups
@onready var backup_choices: OptionButton = %BackupChoices
@onready var backup_details: Label = %BackupDetails
@onready var restore_button: Button = %RestoreButton
@onready var preview: VBoxContainer = %Preview
@onready var import_warning: UIAlert = %ImportWarning
@onready var feedback: UIAlert = %Feedback
@onready var confirm_button: Button = %ConfirmButton
@onready var cancel_button: Button = %CancelButton

# --- State ---

var _selected_backup: Dictionary = {}
var _pending: Dictionary = {}
var _previewing_backup: bool = false
var _exporting: bool = false
var _imported: bool = false

# --- Lifecycle ---

func _ready() -> void:
	var documents: String = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if not documents.is_empty():
		file_dialog.current_dir = documents
	export_button.pressed.connect(_on_export_pressed)
	import_button.pressed.connect(_on_import_pressed)
	backup_choices.item_selected.connect(_on_backup_selected)
	restore_button.pressed.connect(_on_restore_pressed)
	back_button.pressed.connect(_on_back_pressed)
	confirm_button.pressed.connect(_on_confirm_pressed)
	cancel_button.pressed.connect(_on_cancel_pressed)
	file_dialog.file_selected.connect(_on_file_selected)
	SB.save_export_completed.connect(_on_export_completed)
	SB.save_import_previewed.connect(_on_import_previewed)
	SB.save_import_completed.connect(_on_import_completed)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_on_back_pressed()

# --- Handlers ---

func _on_export_pressed() -> void:
	feedback.hide()
	_exporting = true
	file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	file_dialog.title = "Сохранить прогресс в файл"
	file_dialog.current_file = "panda-save-%s.json" % Time.get_date_string_from_system()
	file_dialog.popup_centered_ratio(0.85)


func _on_import_pressed() -> void:
	feedback.hide()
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


func _on_backup_selected(index: int) -> void:
	var path: String = backup_choices.get_item_metadata(index)
	_previewing_backup = true
	SB.save_import_preview_requested.emit(path)
	_previewing_backup = false


func _on_restore_pressed() -> void:
	_show_confirmation(_selected_backup, true)


func _on_export_completed(error: String) -> void:
	if error.is_empty():
		feedback.configure(UIAlert.Kind.SUCCESS, "Прогресс сохранён в файл")
	else:
		feedback.configure(UIAlert.Kind.ERROR, "Не удалось сохранить файл", error)
	export_button.grab_focus()


func _on_import_previewed(result: Dictionary) -> void:
	if _previewing_backup:
		_selected_backup = result.data
		restore_button.visible = not _selected_backup.is_empty()
		backup_details.text = "" if _selected_backup.is_empty() \
			else SaveUtils.backup_summary(_selected_backup.player, _selected_backup.campaign)
	if not result.error.is_empty():
		feedback.configure(UIAlert.Kind.ERROR, "Не удалось загрузить сохранение", result.error)
		if _previewing_backup:
			backup_choices.grab_focus()
		else:
			import_button.grab_focus()
		return
	feedback.hide()
	if not _previewing_backup:
		_show_confirmation(result.data, false)


func _on_confirm_pressed() -> void:
	if not _pending.is_empty():
		SB.save_import_requested.emit(_pending.duplicate(true))


func _on_cancel_pressed() -> void:
	_pending = {}
	preview.hide()
	feedback.hide()
	_show_backups()


func _on_import_completed(error: String) -> void:
	if error.is_empty():
		_imported = true
		_pending = {}
		preview.hide()
		backups.hide()
		import_button.hide()
		export_button.hide()
		restore_button.hide()
		title.text = "Сохранения"
		description.hide()
		feedback.configure(UIAlert.Kind.SUCCESS, "Прогресс загружен")
		footer.show()
		back_button.text = "На карту"
		back_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		back_button.theme_type_variation = &"PrimaryAction"
		back_button.grab_focus()
	else:
		feedback.configure(UIAlert.Kind.ERROR, "Не удалось загрузить прогресс", error)


func _on_back_pressed() -> void:
	if preview.visible:
		_on_cancel_pressed()
		return
	close_dialog({"imported": true} if _imported else {"back": true})

# --- Public ---

func set_data(data: Dictionary) -> void:
	var entries: Array[Dictionary] = []
	entries.assign(data.get("backups", []))
	for entry: Dictionary in entries:
		var local_date: String = entry.date
		var day: String = local_date.get_slice("T", 0)
		var time: String = local_date.get_slice("T", 1).replace("-", ":")
		var date_label: String = "%s.%s.%s, %s" % [day.get_slice("-", 2), day.get_slice("-", 1),
			day.get_slice("-", 0), time]
		if backup_choices.item_count == 0:
			date_label += "   ·   Последняя копия"
		backup_choices.add_item(date_label)
		backup_choices.set_item_metadata(backup_choices.item_count - 1, entry.path)
	_show_backups()
	if not entries.is_empty():
		backup_choices.select(0)
		_on_backup_selected(0)

# --- Private ---

func _show_backups() -> void:
	title.text = "Резервные копии"
	var has_backups: bool = backup_choices.item_count > 0
	description.text = "Резервных копий пока нет."
	description.visible = not has_backups
	backups.visible = has_backups
	backup_choices.show()
	restore_button.visible = not _selected_backup.is_empty()
	footer.show()
	if has_backups:
		backup_choices.grab_focus()
	else:
		import_button.grab_focus()


func _show_confirmation(profile: Dictionary, from_backup: bool) -> void:
	_pending = profile
	if from_backup:
		title.text = "Восстановление копии"
		description.text = backup_choices.get_item_text(backup_choices.selected)
		description.show()
		backup_choices.hide()
		confirm_button.text = "Восстановить"
	else:
		title.text = "Импорт из файла"
		description.hide()
		backups.hide()
		confirm_button.text = "Заменить прогресс"
	import_warning.configure(UIAlert.Kind.WARNING, "Заменить текущий прогресс?",
		"Прохождения, покупки и монеты всех языков будут перезаписаны. Перед этим игра сохранит текущую копию.")
	footer.hide()
	preview.show()
	cancel_button.grab_focus()
