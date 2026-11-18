class_name BaseLevel extends Node2D

# --- Constants ---

const PAUSE: PackedScene = preload("res://components/ui/dialog_pause/dialog_pause.tscn")
const DEV_CONSOLE: PackedScene = preload("res://components/ui/dialog_dev_console/dialog_dev_console.tscn")
# --- Exports ---

@export var in_battle: bool = false

# --- @onready ---
@onready var ui: LevelUI = %UI
@onready var dialog_manager: DialogManager = ui.dialog_manager
@onready var menu_button: Button = ui.menu_button


# --- Lifecycle ---

func _ready() -> void:
	add_to_group("level")
	ui.set_battle_mode(in_battle)
	ui.pause_requested.connect(open_pause)
	SB.dev_console_requested.connect(open_dev_console)


func _unhandled_key_input(event: InputEvent) -> void:
	if Constants.is_dev_console_shortcut(event):
		get_viewport().set_input_as_handled()
		SB.dev_console_requested.emit()
	elif event.is_action_pressed("ui_cancel") and not event.is_echo() and not dialog_manager.is_open:
		get_viewport().set_input_as_handled()
		open_pause()


# --- Public ---

func open_modal(scene: PackedScene, data: Dictionary = {}) -> Dictionary:
	if dialog_manager.is_open:
		return {}
	AM.play_ui_sfx(Constants.Sfx.MENU_OPEN)
	var result: Dictionary = await dialog_manager.open_dialog(scene, data, true)
	AM.play_ui_sfx(Constants.Sfx.MENU_CLOSE)
	return result


func open_dev_console() -> void:
	if not Constants.is_dev_console_enabled() or dialog_manager.is_open:
		return
	var result: Dictionary = await open_modal(DEV_CONSOLE)
	if result.get("map"):
		AM.stop_battle_sfx()
		get_tree().change_scene_to_file.call_deferred(Constants.MAP_SCENE)


func open_pause() -> void:
	var result: Dictionary = await open_modal(PAUSE, {"in_battle": in_battle})
	if result.get("restart"):
		SB.restart_requested.emit()
	elif result.get("map"):
		SB.map_requested.emit()
	elif result.get("exit"):
		get_tree().quit()
