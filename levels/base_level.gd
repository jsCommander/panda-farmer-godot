class_name BaseLevel extends Node2D

# --- Constants ---

const PAUSE: String = "res://components/ui/dialog_pause/ui_dialog_pause.tscn"
const DEV_CONSOLE: String = "res://components/ui/dialog_dev_console/ui_dialog_dev_console.tscn"
const SAVE_TRANSFER: String = "res://components/ui/dialog_save_transfer/ui_dialog_save_transfer.tscn"
const SESSION_LOGS: String = "res://components/ui/dialog_session_logs/ui_dialog_session_logs.tscn"
const LEARNING_LANGUAGE: String = "res://components/ui/dialog_learning_language/ui_dialog_learning_language.tscn"
const SCENE_LOADING: String = "res://components/ui/dialog_scene_loading/ui_dialog_scene_loading.tscn"

# --- Exports ---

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

var _quitting: bool = false
var _previous_auto_accept_quit: bool = true
var level_init: LevelInit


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

# --- Handlers ---

func _on_scene_load_finished(result: GameSceneLoader.Result) -> void:
	if result.error == OK:
		return
	await get_tree().create_timer(3.0, true, false, true).timeout
	quit_game(result.error)

# --- Public ---

static func instantiate_level(prepared: LevelInit) -> BaseLevel:
	assert(prepared != null and prepared.scene != null, "Load the scene before instantiating a level.")
	var level: BaseLevel = prepared.scene.instantiate() as BaseLevel
	assert(level != null, "A level scene must have a BaseLevel root.")
	level.configure_level(prepared)
	return level


func configure_level(prepared: LevelInit) -> void:
	assert(prepared != null and prepared.music != null, "Load the music before configuring a level.")
	level_init = prepared


func open_modal(scene: PackedScene, data: Dictionary = {}) -> Dictionary:
	if _quitting or dialog_manager.is_open:
		return {}
	AM.play_ui_sfx(Constants.Sfx.MENU_OPEN)
	var result: Dictionary = await dialog_manager.open_dialog(scene, data, true)
	AM.play_ui_sfx(Constants.Sfx.MENU_CLOSE)
	return result


func open_loading(data: BaseGameData, title: String, failure_message: String) -> LevelInit:
	if _quitting or dialog_manager.is_open:
		return null
	var loader: GameSceneLoader = GameSceneLoader.new()
	loader.finished.connect(_on_scene_load_finished)
	var response: Dictionary = await dialog_manager.open_dialog(load(SCENE_LOADING) as PackedScene, {
		"title": title,
		"failure_message": failure_message + " Игра закроется.",
		"loader": loader,
		"level": data,
	}, true)
	if _quitting:
		get_tree().paused = true
		return null
	return response["level_init"] as LevelInit


func open_map() -> void:
	var prepared: LevelInit = await open_loading(Constants.WORLD_MAP, "Карта", "Не удалось загрузить карту.")
	if prepared != null:
		open_level(prepared)


func open_level(prepared: LevelInit) -> void:
	get_tree().change_scene_to_node.call_deferred(instantiate_level(prepared))


func open_dev_console() -> void:
	if not Constants.is_dev_console_enabled() or dialog_manager.is_open:
		return
	var result: Dictionary = await open_modal(load(DEV_CONSOLE) as PackedScene)
	if result.get("map"):
		if in_battle:
			SB.map_requested.emit()
		else:
			await open_map()


func open_pause() -> void:
	var result: Dictionary = await open_modal(load(PAUSE) as PackedScene, {"in_battle": in_battle})
	if result.get("restart"):
		SB.restart_requested.emit()
	elif result.get("map"):
		SB.map_requested.emit()
	elif result.get("exit"):
		quit_game()
	elif result.get("learning_language"):
		var language: Dictionary = await open_modal(load(LEARNING_LANGUAGE) as PackedScene, {
			"learning_language": PD.learning_language, "course_ids": DR.course_ids()})
		if language.get("language_changed"):
			await open_map()
		elif language.get("back"):
			open_pause.call_deferred()
	elif result.get("saves"):
		var transfer: Dictionary = await open_modal(load(SAVE_TRANSFER) as PackedScene, {"backups": SD.backup_entries()})
		if transfer.get("imported"):
			await open_map()
		elif transfer.get("back"):
			open_pause.call_deferred()
	elif result.get("logs"):
		var logs: Dictionary = await open_modal(load(SESSION_LOGS) as PackedScene)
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
