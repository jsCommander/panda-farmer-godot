extends CanvasLayer

var shop: Shop
@export var shop_scene: PackedScene

func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("open_shop"):
		if !shop:
			shop = shop_scene.instantiate()
			add_child(shop)
			get_tree().paused = true
			
		else:
			shop.queue_free()
			get_tree().paused = false
	
func _update_score(score: int):
	$CanvasLayer/Score/Label.text = str(score)

func _on_button_button_down() -> void:
	Input.action_press("open_shop")
	Input.action_release("open_shop")
