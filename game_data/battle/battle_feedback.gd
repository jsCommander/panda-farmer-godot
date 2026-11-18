class_name BattleFeedback extends Resource

# --- Exports ---

@export var hit_sound: AudioStream
@export var correct_sound: AudioStream
@export var block_sound: AudioStream
@export var counter_sound: AudioStream
@export var win_sound: AudioStream
@export var lose_sound: AudioStream
@export var coin_sound: AudioStream
@export_range(0.0, 1.0) var volume: float = 0.5
@export var hit_color: Color = Color("5dba96")
@export var block_color: Color = Color("7c95d5")
@export var hurt_color: Color = Color("e98b83")
