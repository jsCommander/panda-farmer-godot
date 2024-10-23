extends Node2D

class_name AnimalsSelectionZone

const SHEEP_PACKED_SCENE: PackedScene = preload("res://scenes/sheep/sheep.tscn")

@onready var spawn_point_1: Node2D = $SpawnPoint1
@onready var spawn_point_2: Node2D = $SpawnPoint2
@onready var spawn_point_3: Node2D = $SpawnPoint3

var spawn_points: Array[Node2D] = []
var game_manager: GameManager

func _ready():
	spawn_points = [spawn_point_1, spawn_point_2, spawn_point_3]
	game_manager = ServiceLocator.get_service(ServiceLocator.Type.GAME_MANAGER)

func spawn_animals(syllables: Array[Syllable]) -> Array[Sheep]:
	var shuffled_spawn_points: Array[Node2D] = spawn_points.duplicate()
	shuffled_spawn_points.shuffle()

	var animals: Array[Sheep] = []

	for spawn_point_index in range(shuffled_spawn_points.size()):
		var spawn_point := shuffled_spawn_points[spawn_point_index]
		var syllable := syllables[spawn_point_index]

		var animal: Sheep = SHEEP_PACKED_SCENE.instantiate()
		
		add_child(animal)
		
		animal.position = spawn_point.position
		
		animal.set_syllable(syllable)
		animals.append(animal)

	return animals

func _on_player_entered() -> void:
	game_manager.handle_panda_arrived_to_scene()

func _on_player_exited() -> void:
	queue_free()
