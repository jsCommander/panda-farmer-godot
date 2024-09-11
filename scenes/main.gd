extends Node2D

@export var shop_scene: PackedScene

var shop: Shop

# Called when the node enters the scene tree for the first time.
func _ready():
	GameManager.set_spawner($Spawner)
	
	if Globals.debug_mode:
		Logger.log_updated.connect($CanvasLayer/InfoPanel.add_line)

	GameManager.game_data.star_count_changed.connect(_update_score)
	_update_score(GameManager.game_data.star_count)
	
func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("open_shop"):
		if !shop:
			shop = shop_scene.instantiate()
			add_child(shop)
			
		else:
			shop.queue_free()
	
func _update_score(score: int):
	$CanvasLayer/Score/Label.text = str(score)
