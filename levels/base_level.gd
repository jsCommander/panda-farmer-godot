class_name BaseLevel extends Node2D

const PAUSE: PackedScene = preload("res://components/ui/dialog_pause/dialog_pause.tscn")
@export var in_battle: bool = false
@onready var dialog_manager: DialogManager = %DialogManager
@onready var menu_button: Button = %MenuButton


func _ready() -> void:
	add_to_group("level")
	menu_button.visible = in_battle
	menu_button.pressed.connect(open_pause)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo() and not dialog_manager.is_open:
		get_viewport().set_input_as_handled()
		open_pause()


func open_modal(scene: PackedScene, data: Dictionary = {}) -> Dictionary:
	if dialog_manager.is_open:
		return {}
	AM.play_ui_sfx(Constants.Sfx.MENU_OPEN)
	var result: Dictionary = await dialog_manager.open_dialog(scene, data, true)
	AM.play_ui_sfx(Constants.Sfx.MENU_CLOSE)
	return result


func open_pause() -> void:
	var result: Dictionary = await open_modal(PAUSE, {"in_battle": in_battle})
	if result.get("restart"):
		SB.restart_requested.emit()
	elif result.get("map"):
		SB.map_requested.emit()
	elif result.get("exit"):
		get_tree().quit()
