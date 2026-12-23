class_name BaseAudioManager extends Node

# --- Exports ---

@export var sfx_pool_size: int = 20
@export var crossfade_duration: float = 2.0

# --- State ---

var _stopping_music: bool = false
var _active_music_player: AudioStreamPlayer
var _standby_music_player: AudioStreamPlayer
var _crossfade_tween: Tween
var _playlist: Array[AudioStream]
var _playlist_index: int = -1
var _sfx_available_players: Array[AudioStreamPlayer]
var _sfx_playing: Dictionary[AudioStreamPlayer, StringName]
var _sfx_queue: Array[AudioManagerSfxItem]

# --- Lifecycle ---

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_create_music_players()
	_create_sfx_pool()
	Log.log_debug(name, "AudioManager ready. SFX pool size: %d" % sfx_pool_size)

# --- Handlers ---

func _on_music_finished(player: AudioStreamPlayer) -> void:
	if player != _active_music_player:
		return
	if _playlist.is_empty():
		player.stream = null
		return
	_playlist_index = (_playlist_index + 1) % _playlist.size()
	if _playlist_index == 0:
		_playlist.shuffle()
	_switch_music(_playlist[_playlist_index], true)


func _on_sfx_finished(player: AudioStreamPlayer) -> void:
	_sfx_playing.erase(player)
	if player in _sfx_available_players:
		return
	if _sfx_queue.size() > 0:
		var item: AudioManagerSfxItem = _sfx_queue.pop_front()
		_play_sfx_on(player, item.stream, item.pitch_scale, item.volume_db, item.group)
	else:
		player.stream = null
		_sfx_available_players.append(player)

# --- Public ---

func play_playlist(streams: Array[AudioStream], crossfade: bool = true) -> void:
	assert(not streams.is_empty(), "A playlist requires at least one audio stream.")
	_playlist.assign(streams)
	_playlist.shuffle()
	_playlist_index = 0
	_switch_music(_playlist[0], crossfade)
	Log.log_info(name, "Started playlist with %d tracks (shuffled)" % _playlist.size())


func play_music(stream: AudioStream, crossfade: bool = true) -> void:
	play_music_stream(stream, crossfade)


func play_music_stream(stream: AudioStream, crossfade: bool = true) -> void:
	assert(stream != null, "Provide a loaded music stream before playback.")
	_playlist.clear()
	_playlist_index = -1
	_switch_music(stream, crossfade)


func stop_music() -> void:
	_playlist.clear()
	if not _active_music_player.playing and not _standby_music_player.playing:
		return
	if _crossfade_tween:
		_crossfade_tween.kill()
	_release_music(_standby_music_player)
	_crossfade_tween = create_tween()
	_crossfade_tween.tween_property(_active_music_player, "volume_db", -80.0, crossfade_duration)
	_crossfade_tween.tween_callback(_release_music.bind(_active_music_player))
	_stopping_music = true
	Log.log_info(name, "Stopping music")


func play_sfx(stream: AudioStream, pitch_variance: float = 0.0, volume: float = 1.0,
		base_pitch: float = 1.0, group: StringName = &"") -> void:
	assert(stream != null, "Provide a loaded sound effect before playback.")
	var pitch: float = maxf(0.01, base_pitch * randf_range(1.0 - pitch_variance, 1.0 + pitch_variance))
	var vol_db: float = linear_to_db(volume)
	if _sfx_available_players.size() > 0:
		var player: AudioStreamPlayer = _sfx_available_players.pop_front()
		_play_sfx_on(player, stream, pitch, vol_db, group)
	else:
		var item: AudioManagerSfxItem = AudioManagerSfxItem.new()
		item.group = group
		item.stream = stream
		item.pitch_scale = pitch
		item.volume_db = vol_db
		_sfx_queue.push_back(item)
		Log.log_warn(name, "SFX pool exhausted, queuing: %s" % stream.resource_path)


func is_sfx_playing(stream: AudioStream, group: StringName = &"") -> bool:
	for player: AudioStreamPlayer in _sfx_playing:
		if _sfx_playing[player] == group and player.stream == stream:
			return true
	return false


func stop_sfx(stream: AudioStream, group: StringName = &"") -> void:
	assert(stream != null, "Specify the sound effect to stop.")
	_stop_sfx(stream, group)


func stop_sfx_group(group: StringName) -> void:
	_stop_sfx(null, group)


func stop_all_sfx() -> void:
	_sfx_queue.clear()
	for player: AudioStreamPlayer in _sfx_playing.keys():
		player.stop()
		_on_sfx_finished(player)

# --- Private ---

func _create_music_players() -> void:
	_active_music_player = AudioStreamPlayer.new()
	_active_music_player.bus = "Music"
	_active_music_player.finished.connect(_on_music_finished.bind(_active_music_player))
	add_child(_active_music_player)
	_standby_music_player = AudioStreamPlayer.new()
	_standby_music_player.bus = "Music"
	_standby_music_player.finished.connect(_on_music_finished.bind(_standby_music_player))
	add_child(_standby_music_player)


func _create_sfx_pool() -> void:
	for _i: int in sfx_pool_size:
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.bus = "Sfx"
		add_child(player)
		player.finished.connect(_on_sfx_finished.bind(player))
		_sfx_available_players.append(player)


func _stop_sfx(stream: AudioStream, group: StringName) -> void:
	_sfx_queue = _sfx_queue.filter(func(item: AudioManagerSfxItem) -> bool:
		return item.group != group or (stream != null and item.stream != stream))
	for player: AudioStreamPlayer in _sfx_playing.keys():
		if _sfx_playing[player] == group and (stream == null or player.stream == stream):
			player.stop()
			_on_sfx_finished(player)


func _release_music(player: AudioStreamPlayer) -> void:
	player.stop()
	player.stream = null


func _switch_music(stream: AudioStream, crossfade: bool) -> void:
	if not _stopping_music and _active_music_player.stream == stream and _active_music_player.playing:
		return
	_stopping_music = false
	if _crossfade_tween:
		_crossfade_tween.kill()
	_release_music(_standby_music_player)
	if crossfade and _active_music_player.playing:
		_crossfade_to(stream)
	else:
		_hard_switch_to(stream)
	Log.log_info(name, "Playing music: %s" % stream.resource_path)


func _crossfade_to(stream: AudioStream) -> void:
	var fading_out: AudioStreamPlayer = _active_music_player
	_standby_music_player.stream = stream
	_standby_music_player.volume_db = -80.0
	_standby_music_player.play()
	_crossfade_tween = create_tween().set_parallel(true)
	_crossfade_tween.tween_property(fading_out, "volume_db", -80.0, crossfade_duration)
	_crossfade_tween.tween_property(_standby_music_player, "volume_db", 0.0, crossfade_duration)
	_crossfade_tween.chain().tween_callback(_release_music.bind(fading_out))
	_swap_music_players()


func _hard_switch_to(stream: AudioStream) -> void:
	_release_music(_active_music_player)
	_standby_music_player.stream = stream
	_standby_music_player.volume_db = 0.0
	_standby_music_player.play()
	_swap_music_players()


func _swap_music_players() -> void:
	var temp: AudioStreamPlayer = _active_music_player
	_active_music_player = _standby_music_player
	_standby_music_player = temp


func _play_sfx_on(player: AudioStreamPlayer, stream: AudioStream, pitch: float, vol_db: float, group: StringName) -> void:
	player.stream = stream
	player.pitch_scale = pitch
	player.volume_db = vol_db
	player.play()
	_sfx_playing[player] = group
