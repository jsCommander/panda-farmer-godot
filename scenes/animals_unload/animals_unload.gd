extends Node2D

class_name AnimalsUnloadScene

func _on_panda_stop_point_entered(_body: Node2D) -> void:
	GameManager.handle_panda_arrived_to_current_scene()
