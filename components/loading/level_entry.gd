class_name LevelEntry extends Resource

# --- State ---

var scene: PackedScene
var music: AudioStream

# --- Lifecycle ---

func _init(loaded_scene: PackedScene, loaded_music: AudioStream) -> void:
	assert(loaded_scene != null and loaded_music != null, "Load the scene and music before entering a level.")
	scene = loaded_scene
	music = loaded_music
