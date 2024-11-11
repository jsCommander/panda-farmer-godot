extends Node2D

class_name ShopZone

const logger_name = "ShopZone"
const item_scene = preload("res://scenes/zones/shop_zone/shop_item.tscn")

@export var items: Array[Item]

@onready var grid = %GridContainer
@onready var shop_ui = %ShopUI
@onready var panda_sprite: PandaSprite = %PandaSprite
@onready var buy_button: Button = %BuyButton
@onready var star_count: Label = %StarCount

var selected_item: Item = null
var shop_item_scenes: Array[ShopItem]

func _ready() -> void:
	GM.star_count_changed.connect(_update_star_count)
	GM.equiped_items_changed.connect(_update_equipped_items)
	_update_star_count(GM.game_data.star_count)
	_update_equipped_items(GM.get_equipped_items_dict())

	for item in _sort_items_by_price(items):
		var shop_item: ShopItem = item_scene.instantiate()
		grid.add_child(shop_item)
		shop_item.set_item(item)

		shop_item.item_clicked.connect(handle_item_selected)
		shop_item_scenes.append(shop_item)

	if selected_item == null:
		handle_item_selected(items[0])

	_update_selected_items()
	panda_sprite.set_animation(PandaSprite.PandaAnimation.IDLE)
	shop_ui.visible = false

func handle_item_selected(item: Item) -> void:
	var is_bought = GM.is_item_bought(item)
	selected_item = item

	if is_bought:
		GM.equip_item(item)
	else:
		Logger.debug(logger_name, "Selected item: %s" % selected_item.id)
		
	_update_selected_items()
	_update_equipped_items(GM.get_equipped_items_dict())
	panda_sprite.set_item(selected_item, !is_bought)
	_update_buy_button(selected_item)

func handle_buy_button_pressed() -> void:
	if !selected_item:
		return

	var is_bought = GM.buy_item(selected_item)

	if is_bought:
		panda_sprite.set_item(selected_item)
		_update_selected_items()
		_update_buy_button(selected_item)

func _update_equipped_items(_items_dict: Dictionary) -> void:
	panda_sprite.reset_items()
	for item in _items_dict.values():
		panda_sprite.set_item(item)

func _update_selected_items() -> void:
	for shop_item in shop_item_scenes:
		if selected_item:
			shop_item.set_selected(shop_item.item.id == selected_item.id)
		else:
			shop_item.set_selected(false)

func _on_exit_button_down() -> void:
	GM._next_state()
	shop_ui.hide()

func _on_player_entered() -> void:
	GM.handle_panda_arrived_to_shop()
	shop_ui.show()

func _on_player_exited() -> void:
	queue_free()

func _update_star_count(count: int) -> void:
	star_count.text = str(count)

func _update_buy_button(item: Item) -> void:
	var is_bought = GM.is_item_bought(item)

	buy_button.disabled = !GM.can_buy_item(item)
	buy_button.text = str(item.price) if !is_bought else "Куплено"
	
func _sort_items_by_price(items: Array[Item]) -> Array[Item]:
	var sorted_items = items.duplicate()
	sorted_items.sort_custom(func(a: Item, b: Item): return a.price < b.price)

	return sorted_items
