class_name AudioProfile extends Resource

# --- Exports ---

@export var map_music: AudioStream
@export var battle_music: AudioStream
@export var click: AudioStream
@export var coin: AudioStream
@export var dash: AudioStream
@export var explosion: AudioStream
@export_range(0.0, 1.0) var music_gain: float = 0.28
@export_range(0.0, 1.0) var ui_gain: float = 0.35
@export_range(0.01, 3.0) var crossfade_seconds: float = 0.45
