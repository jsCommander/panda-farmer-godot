class_name SaveTransferDialog extends BaseDialog

# --- @onready ---

@onready var export_button: Button = %ExportButton
@onready var import_button: Button = %ImportButton
@onready var back_button: Button = %BackButton
@onready var file_dialog: FileDialog = %FileDialog
@onready var preview: VBoxContainer = %Preview
@onready var summary: Label = %Summary
@onready var feedback: Label = %Feedback
@onready var battle_notice: Label = %BattleNotice
@onready var confirm_button: Button = %ConfirmButton
@onready var cancel_button: Button = %CancelButton

# --- State ---

var _pending: Dictionary = {}
var _exporting: bool = false

# --- Lifecycle ---

func _ready() -> void:
	var documents: String = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if not documents.is_empty():
		file_dialog.current_dir = documents
	export_button.pressed.connect(_on_export_pressed)
	import_button.pressed.connect(_on_import_pressed)
	back_button.pressed.connect(func() -> void: close_dialog({"back": true}))
	confirm_button.pressed.connect(_on_confirm_pressed)
	cancel_button.pressed.connect(_on_cancel_pressed)
	file_dialog.file_selected.connect(_on_file_selected)
	SB.save_export_completed.connect(_on_export_completed)
	SB.save_import_previewed.connect(_on_import_previewed)
	SB.save_import_completed.connect(_on_import_completed)
	export_button.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		if preview.visible:
			_on_cancel_pressed()
		else:
			close_dialog({"back": true})

# --- Handlers ---

func _on_export_pressed() -> void:
	_on_cancel_pressed()
	_exporting = true
	file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	file_dialog.title = "Экспорт сохранения"
	file_dialog.current_file = "panda-save-%s.json" % Time.get_date_string_from_system()
	file_dialog.popup_centered_ratio(0.85)


func _on_import_pressed() -> void:
	_on_cancel_pressed()
	_exporting = false
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.title = "Импорт сохранения"
	file_dialog.current_file = ""
	file_dialog.popup_centered_ratio(0.85)


func _on_file_selected(path: String) -> void:
	if _exporting:
		SB.save_export_requested.emit(path)
	else:
		SB.save_import_preview_requested.emit(path)


func _on_export_completed(error: String) -> void:
	feedback.text = "Сохранение экспортировано в JSON." if error.is_empty() else error
	feedback.show()
	export_button.grab_focus()


func _on_import_previewed(result: Dictionary) -> void:
	_pending = {}
	preview.hide()
	if not result.error.is_empty():
		feedback.text = result.error
		feedback.show()
		import_button.grab_focus()
		return
	_pending = result.data.duplicate(true)
	var completed: int = 0
	for rating: Variant in _pending.campaign.level_ratings.values():
		if rating > 0:
			completed += 1
	var version: String = "Формат V%d — миграция не нужна." % result.source_version
	if result.source_version != SaveMigration.SAVE_VERSION:
		version = "Формат V%d → V%d — будет выполнена миграция." % [result.source_version, SaveMigration.SAVE_VERSION]
	summary.text = "%s\nМонеты: %d · Пройдено уровней: %d\nВ коллекции — вещей: %d · Навыков: %d\n\nИмпорт заменит текущий прогресс. Рекомендуем сначала экспортировать его." % [
		version, _pending.player.money, completed, _pending.campaign.owned_item_ids.size(), _pending.campaign.owned_skill_ids.size()]
	feedback.hide()
	preview.show()
	cancel_button.grab_focus()


func _on_confirm_pressed() -> void:
	if not _pending.is_empty():
		SB.save_import_requested.emit(_pending.duplicate(true))


func _on_cancel_pressed() -> void:
	_pending = {}
	preview.hide()
	feedback.hide()
	import_button.grab_focus()


func _on_import_completed(error: String) -> void:
	if error.is_empty():
		close_dialog({"imported": true})
	else:
		feedback.text = error
		feedback.show()

# --- Public ---

func set_data(data: Dictionary) -> void:
	var in_battle: bool = data.get("in_battle", false)
	import_button.disabled = in_battle
	battle_notice.visible = in_battle
