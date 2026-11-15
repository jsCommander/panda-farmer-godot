extends Node

const PAUSE: PackedScene = preload("res://components/ui/dialog_pause/dialog_pause.tscn")
@export var in_battle: bool = true
@onready var dialog_manager: DialogManager = %DialogManager
@onready var menu_button: Button = %MenuButton


func _ready() -> void:
	menu_button.visible = in_battle
	menu_button.pressed.connect(open_pause)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo() and not dialog_manager.is_open:
		get_viewport().set_input_as_handled()
		open_pause()


func open_pause() -> void:
	if dialog_manager.is_open:
		return
	AM.play_ui_sfx(Constants.Sfx.MENU_OPEN)
	var result: Dictionary = await dialog_manager.open_dialog(PAUSE, {"in_battle": in_battle}, true)
	AM.play_ui_sfx(Constants.Sfx.MENU_CLOSE)
	if result.get("restart"):
		SB.restart_requested.emit()
	elif result.get("map"):
		SB.map_requested.emit()
	elif result.get("exit"):
		get_tree().quit()
