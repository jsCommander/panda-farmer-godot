extends Node2D

class_name Spawner

@export var sheep_scene: PackedScene

@onready var spawn_point_1: Node2D = $SpawnPoint1
@onready var spawn_point_2: Node2D = $SpawnPoint2
@onready var spawn_point_3: Node2D = $SpawnPoint3

var spawn_points: Array[Node2D] = []

func _ready():
	spawn_points = [spawn_point_1, spawn_point_2, spawn_point_3]

func spawn_sheeps(syllables: Array[Syllable]) -> Array[Sheep]:
	var shuffled_spawn_points: Array[Node2D] = spawn_points.duplicate()
	shuffled_spawn_points.shuffle()

	var sheeps: Array[Sheep] = []

	for spawn_point_index in range(shuffled_spawn_points.size()):
		var spawn_point := shuffled_spawn_points[spawn_point_index]
		var syllable := syllables[spawn_point_index]

		var sheep: Sheep = sheep_scene.instantiate()
		
		add_child(sheep)
		
		sheep.position = spawn_point.position
		
		sheep.set_text(syllable.name)
		sheeps.append(sheep)

	return sheeps


func _on_panda_stop_point_entered(_body: Node2D) -> void:
	GameManager.handle_panda_arrived_to_sheep_pack()
