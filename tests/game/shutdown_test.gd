extends Node

# --- @onready ---

@onready var SD: GameSaveData = Services.require(Constants.SERVICE_SAVE_DATA) as GameSaveData
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var AM: GameAudioManager = Services.require(Constants.SERVICE_AUDIO) as GameAudioManager

# --- State ---

var _checks: int = 0
var _failures: int = 0

# --- Lifecycle ---

func _ready() -> void:
	if SD.enabled:
		push_error("Use -- --test-profile to protect real saves.")
		get_tree().quit(1)
		return
	_run.call_deferred()

# --- Private ---

func _run() -> void:
	var battle: bool = "--battle" in OS.get_cmdline_user_args()
	var window_close: bool = "--window-close" in OS.get_cmdline_user_args()
	PD.restore({})
	PD.selected_level_id = ""
	if not battle and not window_close:
		PD.campaign.first_landing = false
		PD.campaign.visited_zone_ids.append("forest")
	var level: BaseLevel = (BaseLevel.battle_scene if battle else BaseLevel.map_scene).instantiate()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	await get_tree().create_timer(0.2).timeout
	if not battle and window_close:
		await get_tree().create_timer(3.6).timeout
		var ship: ShopDialog = level.dialog_manager.current_dialog as ShopDialog
		_check(ship != null and ship.captain.is_visible_in_tree() and get_tree().paused,
			"Window close is available during the captain's opening dialogue")
	else:
		_check(level.is_node_ready() and not level.dialog_manager.is_open and not get_tree().paused,
			"The standalone map or battle starts normally before the exit request")
	_check(not get_tree().auto_accept_quit, "A live level routes window-close requests through orderly shutdown")
	_check(AM._active_music_player.playing, "The shutdown fixture has active scene music")
	var playing_before: int = AM._sfx_playing.size()
	for index: int in 100:
		for sound: AudioStream in [Constants.Sfx.CLICK, Constants.Sfx.CONFIRM, Constants.Sfx.HOVER,
			Constants.Sfx.MENU_OPEN, Constants.Sfx.MENU_CLOSE]:
			AM.play_ui_sfx(sound)
	_check(AM._sfx_queue.is_empty() and AM._sfx_playing.size() <= playing_before + 5,
		"Rapid UI cues replace their own previous copy instead of exhausting the shared pool or queuing stale sounds")
	var ui_copies: int = 0
	for player: AudioStreamPlayer in AM._sfx_playing:
		if player.stream == Constants.Sfx.CLICK:
			ui_copies += 1
	_check(ui_copies == 1, "The latest click is still audible, with exactly one active copy")
	AM.play_battle_sfx(Constants.Sfx.HOVER)
	AM.stop_battle_sfx()
	_check(AM.is_sfx_playing(Constants.Sfx.HOVER) and not AM.is_sfx_playing(Constants.Sfx.HOVER, GameAudioManager.SfxGroup.BATTLE),
		"Stopping battle audio preserves the same sound used by the interface")
	var custom_sound: AudioStream = Constants.Sfx.HIT.duplicate() as AudioStream
	AM.play_sfx(custom_sound)
	_check(AM.is_sfx_playing(custom_sound), "A caller can play a new stream directly")
	AM.stop_sfx(custom_sound)
	_check(not AM.is_sfx_playing(custom_sound), "Stopping a stream releases its player")
	AM.play_ui_sfx()
	if window_close:
		get_window().close_requested.emit()
	else:
		level.open_pause()
		_check(level.dialog_manager.is_open and get_tree().paused, "Exit is requested through a real pause dialog")
		var exit_button: Button = level.dialog_manager.current_dialog.get_node("%ExitButton")
		exit_button.pressed.emit()
	_check(get_tree().paused and not AM._active_music_player.playing and not AM._standby_music_player.playing
		and AM._active_music_player.stream == null and AM._standby_music_player.stream == null,
		"Exit stops and releases music before destroying the scene, including from pause")
	_check(AM._sfx_playing.is_empty() and AM._sfx_queue.is_empty(), "Exit also stops pending UI and battle audio")
	level.quit_game()
	_check(not get_tree().auto_accept_quit, "Repeated quit requests do not bypass the pending orderly shutdown")
	print("Shutdown: %d checks, %d failures" % [_checks, _failures])
	if _failures > 0:
		get_tree().quit(1)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
