class_name GameAudioManager extends BaseAudioManager

# --- Enums ---

enum SfxGroup { BATTLE, RESULT }

# --- Constants ---

const MUSIC_CROSSFADE_SECONDS: float = 0.45
const HOVER_COOLDOWN_MSEC: int = 100
const SFX_PITCH_VARIANCE: float = 0.04

# --- Signals ---

signal pronunciation_finished

# --- @onready ---

@onready var SD: GameSaveData = Services.require(Constants.SERVICE_SAVE_DATA) as GameSaveData

# --- State ---

var _last_hover: int = 0
var _pronunciation_player: AudioStreamPlayer

# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	crossfade_duration = MUSIC_CROSSFADE_SECONDS
	_create_pronunciation_player()
	_apply_volume("Music", SD.music_volume)
	_apply_volume("Sfx", SD.sfx_volume)
	_apply_volume("Voice", SD.voice_volume)
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	shutdown()


# --- Handlers ---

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
	play_ui_sfx(Constants.Sfx.HOVER)

# --- Public ---

func shutdown() -> void:
	# Stop before quitting so the audio thread can release active playbacks.
	stop_pronunciation()
	stop_all_sfx()
	if _crossfade_tween != null:
		_crossfade_tween.kill()
	for player: AudioStreamPlayer in [_active_music_player, _standby_music_player]:
		player.stop()
		player.stream = null


func play_ui_sfx(stream: AudioStream = Constants.Sfx.CLICK) -> void:
	# A new UI cue replaces its previous copy instead of building a delayed
	# backlog during rapid browsing.
	stop_sfx(stream)
	play_sfx(stream, SFX_PITCH_VARIANCE)


func play_movement_sfx(stream: AudioStream) -> void:
	stop_sfx(Constants.Sfx.FOOTSTEP)
	stop_sfx(Constants.Sfx.LANDING)
	play_sfx(stream, SFX_PITCH_VARIANCE)


func set_music_volume(value: float) -> void:
	SD.save_audio(value, SD.sfx_volume, SD.voice_volume)
	_apply_volume("Music", SD.music_volume)


func set_sfx_volume(value: float) -> void:
	SD.save_audio(SD.music_volume, value, SD.voice_volume)
	_apply_volume("Sfx", SD.sfx_volume)


func set_voice_volume(value: float) -> void:
	SD.save_audio(SD.music_volume, SD.sfx_volume, value)
	_apply_volume("Voice", SD.voice_volume)
	if SD.voice_volume == 0.0:
		stop_pronunciation()


func play_battle_sfx(stream: AudioStream) -> void:
	stop_sfx(stream, SfxGroup.BATTLE)
	play_sfx(stream, SFX_PITCH_VARIANCE, 1.0, 1.0, SfxGroup.BATTLE)


func stop_battle_sfx() -> void:
	stop_pronunciation()
	stop_sfx_group(SfxGroup.BATTLE)
	stop_result_sfx()


func play_result_sfx(stream: AudioStream, volume: float, pitch: float = 1.0) -> void:
	play_sfx(stream, 0.0, volume, pitch, SfxGroup.RESULT)


func stop_result_sfx(stream: AudioStream = null) -> void:
	if stream == null:
		stop_sfx_group(SfxGroup.RESULT)
	else:
		stop_sfx(stream, SfxGroup.RESULT)


func play_pronunciation(stream: AudioStream) -> void:
	assert(stream != null, "AM: pronunciation requires a loaded AudioStream.")
	assert(_pronunciation_player.stream == null, "AM: finish or cancel the current answer before playing another pronunciation.")
	if SD.voice_volume == 0.0:
		pronunciation_finished.emit()
		return
	_pronunciation_player.stream = stream
	_pronunciation_player.play()


func stop_pronunciation() -> void:
	if _pronunciation_player.stream == null:
		return
	_pronunciation_player.stop()
	_pronunciation_player.stream = null
	pronunciation_finished.emit()

# --- Private ---

func _create_pronunciation_player() -> void:
	_pronunciation_player = AudioStreamPlayer.new()
	_pronunciation_player.name = "AnswerPronunciation"
	_pronunciation_player.bus = "Voice"
	# Unlike menu SFX and music, educational speech follows the modal game pause.
	_pronunciation_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	_pronunciation_player.finished.connect(_on_pronunciation_finished)
	add_child(_pronunciation_player)


func _apply_volume(bus_name: String, value: float) -> void:
	var index: int = AudioServer.get_bus_index(bus_name)
	AudioServer.set_bus_mute(index, value == 0.0)
	AudioServer.set_bus_volume_linear(index, value)
