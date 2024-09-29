extends Node2D

var shop: Shop
@export var shop_scene: PackedScene

# Called when the node enters the scene tree for the first time.
func _ready():
	GameManager.set_panda($Panda)
	GameManager.set_cart($Cart)
	if Globals.debug_mode:
		Logger.log_updated.connect($CanvasLayer/InfoPanel.add_line)
	
	GameManager.game_state_changed.connect(_handle_game_state_changed)

	GameManager._setup_new_round()
	
func _handle_game_state_changed(new_state: GameManager.GameState):
	if new_state == GameManager.GameState.SHOP:
		shop = shop_scene.instantiate()
		$CanvasLayer.add_child(shop)
		get_tree().paused = true

	if new_state == GameManager.GameState.GO_TO_NEXT_SHEEP_PACK:
		shop.queue_free()
		shop = null
		get_tree().paused = false
