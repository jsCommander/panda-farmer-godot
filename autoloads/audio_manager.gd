extends BaseAudioManager

# --- Constants ---

const PROFILE: AudioProfile = preload("res://game_data/audio/default_audio.tres")

# --- State ---

var _volume: float = 0.5
var muted: bool = false
var _last_hover: int = 0

# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	crossfade_duration = PROFILE.crossfade_seconds
	register_music(Constants.Music.MAP, PROFILE.map_music)
	register_music(Constants.Music.BATTLE, PROFILE.battle_music)
	for id: int in [Constants.Sfx.CLICK, Constants.Sfx.HOVER, Constants.Sfx.EQUIP, Constants.Sfx.MENU_OPEN, Constants.Sfx.MENU_CLOSE]:
		register_sfx(id, PROFILE.click)
	for id: int in [Constants.Sfx.PURCHASE, Constants.Sfx.SPAWN, Constants.Sfx.SKILL_SUPPORT]:
		register_sfx(id, PROFILE.coin)
	for id: int in [Constants.Sfx.DASH, Constants.Sfx.SKILL_ATTACK]:
		register_sfx(id, PROFILE.dash)
	register_sfx(Constants.Sfx.ULTIMATE, PROFILE.explosion)
	register_sfx(Constants.Sfx.BURN, PROFILE.explosion)
	register_sfx(Constants.Sfx.POISON, PROFILE.click)
	register_sfx(Constants.Sfx.FREEZE, PROFILE.dash)
	_apply_volume("Music", SD.music_volume)
	_apply_volume("Sfx", SD.sfx_volume)
	muted = SD.sfx_volume == 0.0
	SB.battle_started.connect(_on_battle_started)
	SB.audio_toggle_requested.connect(_on_audio_toggle_requested)
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	shutdown()



# --- Handlers ---

func _on_battle_started(config: BattleData) -> void:
	stop_battle_sfx()
	if _current_music_id != Constants.Music.BATTLE:
		play_playlist([Constants.Music.BATTLE])
	var feedback: BattleFeedback = config.feedback
	_volume = feedback.volume
	register_sfx(Constants.Sfx.HIT, feedback.hit_sound)
	register_sfx(Constants.Sfx.BLOCK, feedback.block_sound)
	register_sfx(Constants.Sfx.COUNTER, feedback.counter_sound)
	register_sfx(Constants.Sfx.WIN, feedback.win_sound)
	register_sfx(Constants.Sfx.LOSE, feedback.lose_sound)
	register_sfx(Constants.Sfx.COIN, feedback.coin_sound)


func _on_audio_toggle_requested() -> void:
	set_sfx_volume(1.0 if muted else 0.0)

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
	if now - _last_hover < 100:
		return
	_last_hover = now
	stop_sfx(Constants.Sfx.HOVER)
	play_sfx(Constants.Sfx.HOVER, 0.02, PROFILE.ui_gain * 0.25)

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
	play_sfx(id, 0.035, PROFILE.ui_gain)

func set_music_volume(value: float) -> void:
	SD.save_audio(value, SD.sfx_volume)
	_apply_volume("Music", SD.music_volume)


func set_sfx_volume(value: float) -> void:
	SD.save_audio(SD.music_volume, value)
	_apply_volume("Sfx", SD.sfx_volume)
	muted = SD.sfx_volume == 0.0
	SB.audio_mute_changed.emit(muted)



func play_battle_sfx(id: Constants.Sfx) -> void:
	if _sfx_registry.get(id) != null:
		# Six simultaneous spawns/status ticks need one cue, not six copies of
		# the same stream that saturate the pool and play late on later turns.
		stop_sfx(id)
		play_sfx(id, 0.04, _volume)


func stop_battle_sfx() -> void:
	# Keep UI confirmation sounds alive across restart/scene navigation.
	for id: int in [Constants.Sfx.HIT, Constants.Sfx.BLOCK, Constants.Sfx.COUNTER,
		Constants.Sfx.WIN, Constants.Sfx.LOSE, Constants.Sfx.COIN, Constants.Sfx.DASH,
		Constants.Sfx.SPAWN, Constants.Sfx.SKILL_ATTACK, Constants.Sfx.SKILL_SUPPORT, Constants.Sfx.ULTIMATE,
		Constants.Sfx.BURN, Constants.Sfx.POISON, Constants.Sfx.FREEZE]:
		stop_sfx(id)
	for player: AudioStreamPlayer in _sfx_available_players:
		player.stream = null

# --- Private ---

func _apply_volume(bus_name: String, value: float) -> void:
	var index: int = AudioServer.get_bus_index(bus_name)
	AudioServer.set_bus_mute(index, value == 0.0)
	var gain: float = PROFILE.music_gain if bus_name == "Music" else 1.0
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(0.001, value * gain)))
