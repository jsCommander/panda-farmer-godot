extends Node2D

func _ready() -> void:
	var game_manager = ServiceLocator.get_service(ServiceLocator.Type.GAME_MANAGER)
	game_manager._set_game_state(GameManager.GameState.GO_TO_SHOP)
	game_manager.game_data.add_to_star_count(100)
