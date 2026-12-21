class_name GameAudioManager extends BaseAudioManager

# --- Constants ---

const MUSIC_CROSSFADE_SECONDS: float = 0.45
const HOVER_COOLDOWN_MSEC: int = 100
const SFX_PITCH_VARIANCE: float = 0.04
const MUTED_VOLUME: float = 0.0
const FULL_VOLUME: float = 1.0

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var SD: GameSaveData = Services.require(Constants.SERVICE_SAVE_DATA) as GameSaveData

# --- State ---

var muted: bool = false
var _last_hover: int = 0
var _pronunciation_player: AudioStreamPlayer

# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	crossfade_duration = MUSIC_CROSSFADE_SECONDS
	_register_audio()
	_create_pronunciation_player()
	_apply_volume("Music", SD.music_volume)
	_apply_volume("Sfx", SD.sfx_volume)
	_apply_volume("Voice", SD.voice_volume)
	muted = SD.sfx_volume == MUTED_VOLUME
	SB.battle_started.connect(_on_battle_started)
	SB.audio_toggle_requested.connect(_on_audio_toggle_requested)
	SB.answer_pronunciation_requested.connect(_on_answer_pronunciation_requested)
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	shutdown()



# --- Handlers ---

func _on_battle_started() -> void:
	stop_battle_sfx()
	if _current_music_id != Constants.Music.BATTLE:
		play_playlist([Constants.Music.BATTLE])


func _on_audio_toggle_requested() -> void:
	set_sfx_volume(FULL_VOLUME if muted else MUTED_VOLUME)


func _on_answer_pronunciation_requested(stream: AudioStream) -> void:
	assert(stream != null, "AM: pronunciation requests require an assigned AudioStream.")
	assert(_pronunciation_player.stream == null, "AM: finish or cancel the current answer before requesting another pronunciation.")
	if SD.voice_volume == MUTED_VOLUME:
		SB.answer_pronunciation_finished.emit()
		return
	_pronunciation_player.stream = stream
	_pronunciation_player.play()


func _on_pronunciation_finished() -> void:
	stop_pronunciation()


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		node.pressed.connect(func() -> void: play_ui_sfx())
		node.mouse_entered.connect(_on_ui_hover)
		node.focus_entered.connect(_on_ui_hover)
	elif node is Slider:
		node.drag_started.connect(func() -> void: play_ui_sfx())
		node.drag_ended.connect(func(_changed: bool) -> void: play_ui_sfx())


func _on_ui_hover() -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_hover < HOVER_COOLDOWN_MSEC:
		return
	_last_hover = now
	stop_sfx(Constants.Sfx.HOVER)
	play_sfx(Constants.Sfx.HOVER, SFX_PITCH_VARIANCE)

# --- Public ---

func shutdown() -> void:
	# Stop before quitting so the audio thread can release active MP3 playbacks.
	_playlist.clear()
	stop_battle_sfx()
	for id: int in Constants.Sfx.values():
		stop_sfx(id)
	if _crossfade_tween != null:
		_crossfade_tween.kill()
	for player: AudioStreamPlayer in [_active_music_player, _standby_music_player]:
		player.stop()
		player.stream = null


func play_map_music() -> void:
	if _current_music_id != Constants.Music.MAP:
		play_playlist([Constants.Music.MAP])


func play_ui_sfx(id: Constants.Sfx = Constants.Sfx.CLICK) -> void:
	# A new UI cue replaces its previous copy instead of building a delayed
	# backlog during rapid browsing.
	stop_sfx(id)
	play_sfx(id, SFX_PITCH_VARIANCE)


func play_movement_sfx(id: Constants.Sfx) -> void:
	stop_sfx(Constants.Sfx.FOOTSTEP)
	stop_sfx(Constants.Sfx.LANDING)
	play_sfx(id, SFX_PITCH_VARIANCE)


func set_music_volume(value: float) -> void:
	SD.save_audio(value, SD.sfx_volume, SD.voice_volume)
	_apply_volume("Music", SD.music_volume)


func set_sfx_volume(value: float) -> void:
	SD.save_audio(SD.music_volume, value, SD.voice_volume)
	_apply_volume("Sfx", SD.sfx_volume)
	muted = SD.sfx_volume == MUTED_VOLUME
	SB.audio_mute_changed.emit(muted)


func set_voice_volume(value: float) -> void:
	SD.save_audio(SD.music_volume, SD.sfx_volume, value)
	_apply_volume("Voice", SD.voice_volume)
	if SD.voice_volume == MUTED_VOLUME:
		stop_pronunciation()


func play_battle_sfx(id: Constants.Sfx) -> void:
	if _sfx_registry.get(id) != null:
		# Six simultaneous spawns/status ticks need one cue, not six copies of
		# the same stream that saturate the pool and play late on later turns.
		stop_sfx(id)
		play_sfx(id, SFX_PITCH_VARIANCE)


func stop_battle_sfx() -> void:
	stop_pronunciation()
	# Keep UI confirmation sounds alive across restart/scene navigation.
	for id: int in [Constants.Sfx.HIT, Constants.Sfx.BLOCK, Constants.Sfx.COUNTER,
		Constants.Sfx.WIN, Constants.Sfx.LOSE, Constants.Sfx.COIN, Constants.Sfx.DASH,
		Constants.Sfx.SPAWN, Constants.Sfx.SKILL_ATTACK, Constants.Sfx.SKILL_SUPPORT, Constants.Sfx.ULTIMATE,
		Constants.Sfx.BURN, Constants.Sfx.POISON, Constants.Sfx.FREEZE, Constants.Sfx.CORRECT,
		Constants.Sfx.RESULT_TICK, Constants.Sfx.RESULT_SETTLE, Constants.Sfx.RESULT_REVEAL]:
		stop_sfx(id)
	for player: AudioStreamPlayer in _sfx_available_players:
		player.stream = null


func stop_pronunciation() -> void:
	if _pronunciation_player.stream == null:
		return
	_pronunciation_player.stop()
	_pronunciation_player.stream = null
	SB.answer_pronunciation_finished.emit()

# --- Private ---

func _create_pronunciation_player() -> void:
	_pronunciation_player = AudioStreamPlayer.new()
	_pronunciation_player.name = "AnswerPronunciation"
	_pronunciation_player.bus = "Voice"
	# Unlike menu SFX and music, educational speech follows the modal game pause.
	_pronunciation_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	_pronunciation_player.finished.connect(_on_pronunciation_finished)
	add_child(_pronunciation_player)


func _register_audio() -> void:
	register_music(Constants.Music.MAP, preload("res://assets/audio/map_calm.mp3"))
	register_music(Constants.Music.BATTLE, preload("res://assets/audio/battle_music_v1.mp3"))
	register_sfx(Constants.Sfx.CLICK, preload("res://assets/audio/sfx/ui_click.wav"))
	register_sfx(Constants.Sfx.HOVER, preload("res://assets/audio/sfx/ui_hover.wav"))
	register_sfx(Constants.Sfx.MENU_OPEN, preload("res://assets/audio/sfx/ui_open.wav"))
	register_sfx(Constants.Sfx.MENU_CLOSE, preload("res://assets/audio/sfx/ui_back.wav"))
	for id: int in [Constants.Sfx.PURCHASE, Constants.Sfx.EQUIP]:
		register_sfx(id, preload("res://assets/audio/sfx/ui_confirm.wav"))
	register_sfx(Constants.Sfx.DASH, preload("res://assets/audio/sfx/whoosh.wav"))
	for id: int in [Constants.Sfx.SPAWN, Constants.Sfx.LANDING]:
		register_sfx(id, preload("res://assets/audio/sfx/landing.wav"))
	register_sfx(Constants.Sfx.FOOTSTEP, preload("res://assets/audio/sfx/footstep.wav"))
	for id: int in [Constants.Sfx.SKILL_ATTACK, Constants.Sfx.SKILL_SUPPORT, Constants.Sfx.ULTIMATE,
		Constants.Sfx.BURN, Constants.Sfx.POISON, Constants.Sfx.FREEZE, Constants.Sfx.ISLAND_CHARGE]:
		register_sfx(id, preload("res://assets/audio/sfx/magic.wav"))
	register_sfx(Constants.Sfx.HIT, preload("res://assets/audio/sfx/hit.wav"))
	register_sfx(Constants.Sfx.CORRECT, preload("res://assets/audio/sfx/correct.wav"))
	register_sfx(Constants.Sfx.BLOCK, preload("res://assets/audio/sfx/incorrect.wav"))
	register_sfx(Constants.Sfx.COUNTER, preload("res://assets/audio/sfx/hit.wav"))
	for id: int in [Constants.Sfx.WIN, Constants.Sfx.ISLAND_REVEAL]:
		register_sfx(id, preload("res://assets/audio/sfx/complete.wav"))
	register_sfx(Constants.Sfx.LOSE, preload("res://assets/audio/sfx/incorrect.wav"))
	register_sfx(Constants.Sfx.COIN, preload("res://assets/audio/sfx/reward.wav"))
	register_sfx(Constants.Sfx.RESULT_TICK, preload("res://assets/audio/sfx/ui_hover.wav"))
	register_sfx(Constants.Sfx.RESULT_SETTLE, preload("res://assets/audio/sfx/ui_back.wav"))
	register_sfx(Constants.Sfx.RESULT_REVEAL, preload("res://assets/audio/sfx/reward.wav"))


func _apply_volume(bus_name: String, value: float) -> void:
	var index: int = AudioServer.get_bus_index(bus_name)
	AudioServer.set_bus_mute(index, value == MUTED_VOLUME)
	AudioServer.set_bus_volume_linear(index, value)
