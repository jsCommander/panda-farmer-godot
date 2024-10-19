extends Node2D

class_name ShopScene

var game_manager: GameManager

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	game_manager = ServiceLocator.get_service(ServiceLocator.Type.GAME_MANAGER)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	pass


func _on_panda_stop_point_body_entered(_body: Node2D) -> void:
	game_manager.handle_panda_arrived_to_shop()
	%ShopUI.show()
