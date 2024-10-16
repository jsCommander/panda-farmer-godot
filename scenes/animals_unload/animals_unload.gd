extends Node2D

class_name AnimalsUnloadScene

func _on_panda_stop_point_entered(_body: Node2D) -> void:
	GameManager.handle_panda_arrived_to_scene()


func _on_barn_enter_body_entered(body: Node2D) -> void:
	var animal: Sheep = body as Sheep
	animal.queue_free()

	GameManager.game_data.add_to_star_count(1)
