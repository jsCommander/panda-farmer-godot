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

func spawn(text: String, spawn_position: Vector2) -> Sheep:
	var sheep = scene_to_spawn.instantiate() as Sheep
	sheep.position = spawn_position

	add_child(sheep)
	
	sheep.name = scene_name + str(spawn_count)
	sheep.set_text(text)
	spawn_count += 1


	Logger.info("spawned " + sheep.name)
	return sheep

func spawn_array(texts: Array) -> Array[Sheep]:
	var empty_spawn_points = spawn_points.filter(func(point): return point.is_empty())

	var sheeps: Array[Sheep] = []

	for text in texts:
		var spawn_point = empty_spawn_points.pop_back()
		var sheep = spawn(text, spawn_point.global_position)
		sheeps.append(sheep)

	return sheeps

func _get_spawn_position():
	var empty_spawn_points = spawn_points.filter(func(point): return point.is_empty())
	print(empty_spawn_points.size())

	var spawn_point = empty_spawn_points[randi() % empty_spawn_points.size()]
	return spawn_point.global_position
