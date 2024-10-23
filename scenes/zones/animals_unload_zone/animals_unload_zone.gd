extends Node2D

class_name AnimalsUnloadZone

var game_manager: GameManager

func _ready():
	game_manager = ServiceLocator.get_service(ServiceLocator.Type.GAME_MANAGER)

func _on_player_entered() -> void:
	game_manager.handle_panda_arrived_to_scene()

func _on_player_exited() -> void:
	queue_free()

func _on_barn_enter(body: Node2D) -> void:
	var animal: Sheep = body as Sheep
	animal.queue_free()

	game_manager.game_data.add_to_star_count(1)
