extends Node2D

# Called when the node enters the scene tree for the first time.
func _ready():
	GameManager.set_spawner($Spawner)
	
	if Globals.debug_mode:
		Logger.log_updated.connect($CanvasLayer/InfoPanel.add_line)

	GameManager.score_updated.connect(_update_score)
	_update_score(0)
	
func _update_score(score: int):
	$CanvasLayer/Score/Label.text = str(score)
