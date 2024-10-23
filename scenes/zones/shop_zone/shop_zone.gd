extends Node2D

class_name ShopZone

const item_scene = preload("res://scenes/zones/shop_zone/shop_item.tscn")

@export var items: Array[Item]

@onready var _grid = %GridContainer
@onready var price_label = %PriceLabel
@onready var price_block = %PriceBlock
@onready var eqip_icon = %EqipIcon
@onready var shop_ui = %ShopUI

var selected_item: Item = null
var shop_item_scenes: Array[ShopItem]

var game_manager: GameManager

func _ready() -> void:
	game_manager = ServiceLocator.get_service(ServiceLocator.Type.GAME_MANAGER)

	for item in items:
		var shop_item: ShopItem = item_scene.instantiate()
		shop_item.update_item(item)
		_grid.add_child(shop_item)
		shop_item.item_selected.connect(set_selected_item)
		shop_item_scenes.append(shop_item)
		
	if selected_item == null:
		set_selected_item(items[0])

	_update_selected_and_eqipped_items()

func set_selected_item(item: Item) -> void:
	selected_item = item
	
	if !selected_item:
		return
	
	var is_unblocked = game_manager.game_data.is_item_unblocked(item)
	
	if !is_unblocked:
		price_label.text = str(item.price)
		
		price_block.visible = true
		eqip_icon.visible = false
	else:
		price_block.visible = false
		eqip_icon.visible = true
		
	var shop_items = _grid.get_children() as Array[ShopItem]
	
	for shop_item in shop_items:
		shop_item.selected = shop_item.item == item

func _on_eqip_button_down() -> void:
	var is_unblocked = game_manager.game_data.is_item_unblocked(selected_item)

	if is_unblocked:
		game_manager.game_data.set_hand_item(selected_item)
	elif game_manager.game_data.can_buy_item(selected_item):
		game_manager.game_data.buy_item(selected_item)
		price_block.visible = false
		eqip_icon.visible = true
		
	_update_selected_and_eqipped_items()

func _update_selected_and_eqipped_items() -> void:
	for shop_item in shop_item_scenes:
		shop_item.eqipped = shop_item.item == game_manager.game_data.hand_item
		shop_item.selected = shop_item.item == selected_item

func _on_next_button_down() -> void:
	game_manager._next_state()
	shop_ui.hide()

func _on_player_entered() -> void:
	game_manager.handle_panda_arrived_to_shop()
	shop_ui.show()

func _on_player_exited() -> void:
	queue_free()
