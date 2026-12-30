class_name BaseLevel extends Node2D

# --- Exports ---

@export var pause_scene: PackedScene
@export var dev_console_scene: PackedScene
@export var save_transfer_scene: PackedScene
@export var session_logs_scene: PackedScene
@export var learning_language_scene: PackedScene
@export var in_battle: bool = false

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var SD: GameSaveData = Services.require(Constants.SERVICE_SAVE_DATA) as GameSaveData
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var AM: GameAudioManager = Services.require(Constants.SERVICE_AUDIO) as GameAudioManager
@onready var ui: LevelUI = %UI
@onready var dialog_manager: DialogManager = ui.dialog_manager
@onready var menu_button: Button = ui.menu_button

# --- State ---

static var map_scene: PackedScene
static var battle_scene: PackedScene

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


func open_map() -> void:
	if not _quitting and not dialog_manager.is_open:
		get_tree().change_scene_to_packed.call_deferred(map_scene)


func open_battle() -> void:
	get_tree().change_scene_to_packed.call_deferred(battle_scene)


func open_dev_console() -> void:
	if not Constants.is_dev_console_enabled() or dialog_manager.is_open:
		return
	var result: Dictionary = await open_modal(dev_console_scene)
	if result.get("new_game"):
		_quitting = true
		AM.stop_battle_sfx()
		get_tree().change_scene_to_file.call_deferred(ProjectSettings.get_setting("application/run/main_scene"))
	elif result.get("map"):
		if in_battle:
			SB.map_requested.emit()
		else:
			open_map()


func open_pause(can_restart: bool = true) -> void:
	var result: Dictionary = await open_modal(pause_scene, {"in_battle": in_battle, "can_restart": can_restart})
	if result.get("restart"):
		SB.restart_requested.emit()
	elif result.get("map"):
		SB.map_requested.emit()
	elif result.get("exit"):
		quit_game()
	elif result.get("learning_language"):
		var language: Dictionary = await open_modal(learning_language_scene, {
			"learning_language": PD.learning_language, "course_ids": DR.course_ids()})
		if language.get("language_changed"):
			open_map()
		elif language.get("back"):
			open_pause.call_deferred()
	elif result.get("saves"):
		var transfer: Dictionary = await open_modal(save_transfer_scene, {"backups": SD.backup_entries()})
		if transfer.get("imported"):
			open_map()
		elif transfer.get("back"):
			open_pause.call_deferred()
	elif result.get("logs"):
		var logs: Dictionary = await open_modal(session_logs_scene)
		if logs.get("back"):
			open_pause.call_deferred()


func quit_game(exit_code: int = 0) -> void:
	if _quitting:
		return
	_quitting = true
	get_tree().paused = true
	AM.shutdown()
	await get_tree().process_frame
	# MP3 stop requests need an audio/update cycle before the tree is destroyed.
	# A nonblocking, real-time grace period also works when exiting a paused game.
	await get_tree().create_timer(0.1, true, false, true).timeout
	get_tree().quit(exit_code)
