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

func spawn(sheep_number: int):
	var spawn_scene = scene_to_spawn.instantiate()
	spawn_scene.position = _get_spawn_position()

	add_child(spawn_scene)
	
	spawn_scene.name = scene_name + str(spawn_count)
	spawn_scene.set_number(sheep_number)
	spawn_scene.set_random_color()
	spawn_count += 1

	Logger.info("spawned " + spawn_scene.name)

func _get_spawn_position():
	var spawn_point = spawn_points[randi() % spawn_points.size()]
	return spawn_point.global_position
