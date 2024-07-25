extends Node2D

# Called when the node enters the scene tree for the first time.
func _ready():
	$Spawner.is_valid_position = GameManager.is_position_valid
	Logger.log_updated.connect($CanvasLayer/InfoPanel.add_line)
