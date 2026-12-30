class_name DevConsoleDialog extends BaseDialog

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var close_button: Button = %CloseButton
@onready var reset_save_button: Button = %ResetSaveButton
@onready var resources_button: Button = %ResourcesButton
@onready var reset_purchases_button: Button = %ResetPurchasesButton
@onready var reveal_codex_button: Button = %RevealCodexButton
@onready var reset_codex_button: Button = %ResetCodexButton
@onready var confirm_button: Button = %ConfirmButton
@onready var cancel_button: Button = %CancelButton
@onready var resource_description: Label = %ResourceDescription
@onready var feedback: Label = %Feedback
@onready var confirm_actions: HBoxContainer = %ConfirmActions

# --- State ---

var _pending_action: int = -1

# --- Lifecycle ---

func _ready() -> void:
	if not Constants.is_dev_console_enabled():
		queue_free()
		return
	close_button.pressed.connect(func() -> void: close_dialog({}))
	reset_save_button.pressed.connect(_on_action_pressed.bind(Constants.DevConsoleCommand.RESET_PROGRESS))
	resources_button.pressed.connect(_on_action_pressed.bind(Constants.DevConsoleCommand.GRANT_RESOURCES))
	reset_purchases_button.pressed.connect(_on_action_pressed.bind(Constants.DevConsoleCommand.RESET_PURCHASES))
	reveal_codex_button.pressed.connect(_on_action_pressed.bind(Constants.DevConsoleCommand.REVEAL_CODEX))
	reset_codex_button.pressed.connect(_on_action_pressed.bind(Constants.DevConsoleCommand.RESET_CODEX))
	confirm_button.pressed.connect(_on_confirm_pressed)
	cancel_button.pressed.connect(cancel_confirmation)
	SB.dev_console_command_executed.connect(_on_command_executed)
	resource_description.text = "Не меньше %d монет. Кубки за все уровни." % Constants.DEV_MONEY
	show_feedback("")
	close_button.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if Constants.is_dev_console_shortcut(event):
		accept_event()
		close_dialog({})
	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		accept_event()
		if not cancel_confirmation():
			close_dialog({})

# --- Handlers ---

func _on_command_executed(command: Constants.DevConsoleCommand, error: Error) -> void:
	if _closing:
		return
	if error != OK:
		show_feedback("Не удалось сохранить изменения: " + error_string(error), true)
	elif command == Constants.DevConsoleCommand.RESET_PROGRESS:
		close_dialog({"new_game": true})
	elif command == Constants.DevConsoleCommand.RESET_PURCHASES:
		close_dialog({"map": true})
	else:
		show_feedback("Готово")


func _on_action_pressed(command: Constants.DevConsoleCommand) -> void:
	if not Constants.is_dev_console_enabled() or _closing:
		return
	if command in [Constants.DevConsoleCommand.GRANT_RESOURCES, Constants.DevConsoleCommand.REVEAL_CODEX]:
		show_feedback("")
		SB.execute_dev_console_command.emit(command)
		return
	_pending_action = command
	match command:
		Constants.DevConsoleCommand.RESET_PROGRESS:
			feedback.text = "Стереть прогресс текущего языка и начать заново на корабле? Это нельзя отменить."
		Constants.DevConsoleCommand.RESET_PURCHASES:
			feedback.text = "Сбросить покупки без возврата монет и выйти на карту?"
		Constants.DevConsoleCommand.RESET_CODEX:
			feedback.text = "Скрыть все записи кодекса?"
	feedback.theme_type_variation = &"Warning"
	feedback.show()
	confirm_actions.show()
	cancel_button.grab_focus()


func _on_confirm_pressed() -> void:
	if _pending_action < 0 or not Constants.is_dev_console_enabled() or _closing:
		return
	var command: Constants.DevConsoleCommand = _pending_action as Constants.DevConsoleCommand
	show_feedback("")
	SB.execute_dev_console_command.emit(command)

# --- Public ---

func show_feedback(message: String, failed: bool = false) -> void:
	_pending_action = -1
	confirm_actions.hide()
	feedback.text = message
	feedback.visible = not message.is_empty()
	feedback.theme_type_variation = &"Warning" if failed else &"Label"


func cancel_confirmation() -> bool:
	if _pending_action < 0:
		return false
	show_feedback("")
	close_button.grab_focus()
	return true
