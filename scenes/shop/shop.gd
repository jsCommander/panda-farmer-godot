extends Node2D

class_name ShopScene

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass


func _on_panda_stop_point_body_entered(body: Node2D) -> void:
	GameManager.handle_panda_arrived_to_shop()
	$ShopUI.show()
