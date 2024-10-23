extends Node2D

class_name PlayerDetector

signal player_entered
signal player_exited

func _on_player_entered(_body: Node2D) -> void:
	player_entered.emit()

func _on_player_exited(_body: Node2D) -> void:
	player_exited.emit()
