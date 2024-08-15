extends Node2D

class_name Spawner

@export var scene_to_spawn: PackedScene
@export var scene_name: String

var spawn_points: Array[SpawnPoint] = []
var spawn_count = 0

func _ready():
	for child in get_children():
		if child is SpawnPoint:
			spawn_points.append(child)

func spawn(text: String):
	var sheep = scene_to_spawn.instantiate() as Sheep
	sheep.position = _get_spawn_position()

	add_child(sheep)
	
	sheep.name = scene_name + str(spawn_count)
	sheep.set_text(text)
	spawn_count += 1


	Logger.info("spawned " + sheep.name)

func _get_spawn_position():
	var spawn_point = spawn_points[randi() % spawn_points.size()]
	return spawn_point.global_position
