class_name BaseLevel extends Node2D

# --- Constants ---

const PAUSE: PackedScene = preload("res://components/ui/dialog_pause/ui_dialog_pause.tscn")
const DEV_CONSOLE: PackedScene = preload("res://components/ui/dialog_dev_console/ui_dialog_dev_console.tscn")
const SAVE_TRANSFER: PackedScene = preload("res://components/ui/dialog_save_transfer/ui_dialog_save_transfer.tscn")
const LEARNING_LANGUAGE: PackedScene = preload("res://components/ui/dialog_learning_language/ui_dialog_learning_language.tscn")

# --- Exports ---

@export var in_battle: bool = false

# --- @onready ---
@onready var ui: LevelUI = %UI
@onready var dialog_manager: DialogManager = ui.dialog_manager
@onready var menu_button: Button = ui.menu_button

# --- State ---

var _quitting: bool = false
var _previous_auto_accept_quit: bool = true


# --- Lifecycle ---

func _ready() -> void:
	add_to_group("level")
	ui.pause_requested.connect(open_pause)
	SB.dev_console_requested.connect(open_dev_console)
	_previous_auto_accept_quit = get_tree().auto_accept_quit
	get_tree().auto_accept_quit = false
	get_window().close_requested.connect(quit_game)


func _exit_tree() -> void:
	get_tree().auto_accept_quit = _previous_auto_accept_quit


func _unhandled_key_input(event: InputEvent) -> void:
	if Constants.is_dev_console_shortcut(event):
		get_viewport().set_input_as_handled()
		SB.dev_console_requested.emit()
	elif event.is_action_pressed("ui_cancel") and not event.is_echo() and not dialog_manager.is_open:
		get_viewport().set_input_as_handled()
		open_pause()


# --- Public ---

func open_modal(scene: PackedScene, data: Dictionary = {}) -> Dictionary:
	if _quitting or dialog_manager.is_open:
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
		quit_game()
	elif result.get("learning_language"):
		var language: Dictionary = await open_modal(LEARNING_LANGUAGE, {
			"learning_language": PD.learning_language, "learning_courses": DR.learning_courses})
		if language.get("language_changed"):
			get_tree().change_scene_to_file.call_deferred(Constants.MAP_SCENE)
		elif language.get("back"):
			open_pause.call_deferred()
	elif result.get("saves"):
		var transfer: Dictionary = await open_modal(SAVE_TRANSFER, {"backups": SD.backup_entries()})
		if transfer.get("imported"):
			get_tree().change_scene_to_file.call_deferred(Constants.MAP_SCENE)
		elif transfer.get("back"):
			open_pause.call_deferred()


func quit_game() -> void:
	if _quitting:
		return
	_quitting = true
	get_tree().paused = true
	AM.shutdown()
	await get_tree().process_frame
	# MP3 stop requests need an audio/update cycle before the tree is destroyed.
	# A nonblocking, real-time grace period also works when exiting a paused game.
	await get_tree().create_timer(0.1, true, false, true).timeout
	get_tree().quit()
