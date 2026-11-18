class_name AudioProfile extends Resource

# --- Exports ---

@export var map_music: AudioStream
@export var battle_music: AudioStream
@export var click: AudioStream
@export var hover: AudioStream
@export var confirm: AudioStream
@export var menu_open: AudioStream
@export var menu_close: AudioStream
@export var coin: AudioStream
@export var dash: AudioStream
@export var magic: AudioStream
@export var landing: AudioStream
@export var footstep: AudioStream
@export_range(0.0, 1.0) var music_gain: float = 0.28
@export_range(0.0, 1.0) var ui_gain: float = 0.35
@export_range(0.0, 1.0) var movement_gain: float = 0.22
@export_range(0.0, 1.0) var answer_gain: float = 0.6
@export_range(0.0, 1.0) var status_gain: float = 0.3
@export_range(0.01, 3.0) var crossfade_seconds: float = 0.45
