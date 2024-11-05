extends Node2D

class_name AnimalsUnloadZone

func _on_player_entered() -> void:
	GM.handle_panda_arrived_to_scene()

func _on_player_exited() -> void:
	queue_free()

func _on_barn_enter(body: Node2D) -> void:
	var animal: Sheep = body as Sheep
	animal.queue_free()

	GM.game_data.add_to_star_count(1)
