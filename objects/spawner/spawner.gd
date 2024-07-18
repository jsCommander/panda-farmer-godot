extends Node2D

@export var scene_to_spawn: PackedScene
@export var spawn_interval: float = 1.0
@export var spawn_path: PathFollow2D
@export var max_entities: int = 10
@export var max_attempts: int = 10
@export var is_valid_position: Callable

@onready var spawn_timer := $Timer

var entities: Array = []
var spawn_count = 0

func _ready():
	spawn_timer.wait_time = spawn_interval
	spawn_timer.start()

func spawn():
	if entities.size() >= max_entities:
		return

	var spawn_scene = scene_to_spawn.instantiate()
	var attempts = 0

	while attempts < max_attempts:
		var spawn_position = _get_spawn_position()

		if is_valid_position.call(spawn_position):
			spawn_scene.position = spawn_position
			add_child(spawn_scene)
			entities.append(spawn_scene)
			spawn_scene.name = "sheep" + str(spawn_count)
			Logger.info("spawned " + spawn_scene.name)
			return

		attempts += 1
	
	Logger.error("Failed to spawn scene after " + str(max_attempts) + "attempts")

func _get_spawn_position():
	spawn_path.progress_ratio = randf()
	return spawn_path.position
