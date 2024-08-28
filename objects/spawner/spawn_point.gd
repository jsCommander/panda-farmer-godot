extends Node2D

class_name SpawnPoint

var bodies = {}

func is_empty() -> bool:
	return bodies.size() == 0


func _on_area_2d_body_entered(body: Node2D) -> void:
	bodies[body] = true


func _on_area_2d_body_exited(body: Node2D) -> void:
	bodies.erase(body)
