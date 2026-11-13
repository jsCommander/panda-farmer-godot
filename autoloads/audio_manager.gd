extends BaseAudioManager

# --- State ---

var _volume: float = 0.5
var muted: bool = false

# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	SB.battle_started.connect(_on_battle_started)
	SB.audio_toggle_requested.connect(_on_audio_toggle_requested)


func _exit_tree() -> void:
	stop_battle_sfx()

# --- Handlers ---

func _on_battle_started(config: BattleData) -> void:
	stop_battle_sfx()
	var feedback: BattleFeedback = config.feedback
	_volume = feedback.volume
	register_sfx(Constants.Sfx.HIT, feedback.hit_sound)
	register_sfx(Constants.Sfx.BLOCK, feedback.block_sound)
	register_sfx(Constants.Sfx.COUNTER, feedback.counter_sound)
	register_sfx(Constants.Sfx.WIN, feedback.win_sound)
	register_sfx(Constants.Sfx.LOSE, feedback.lose_sound)


func _on_audio_toggle_requested() -> void:
	muted = not muted
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Sfx"), muted)
	SB.audio_mute_changed.emit(muted)

# --- Public ---

func play_battle_sfx(id: Constants.Sfx) -> void:
	if _sfx_registry.get(id) != null:
		play_sfx(id, 0.04, _volume)


func stop_battle_sfx() -> void:
	_sfx_queue.clear()
	for id: int in Constants.Sfx.values():
		stop_sfx(id)
	for player: AudioStreamPlayer in _sfx_available_players:
		player.stream = null
