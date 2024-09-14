extends Control

class_name Shop

@export var items: Array[Item]
@export var item_scene: PackedScene

@onready var grid := $PanelContainer/MarginContainer/VBoxContainer/GridContainer
@onready var price_label := $PanelContainer/MarginContainer/VBoxContainer/HBoxContainer/Button/PriceBlock/PriceLabel
@onready var price_block := $PanelContainer/MarginContainer/VBoxContainer/HBoxContainer/Button/PriceBlock
@onready var eqip_icon := $PanelContainer/MarginContainer/VBoxContainer/HBoxContainer/Button/EqipIcon

var selected_item: Item = null
var items_dict = {}

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	for item in items:
		var shop_item: ShopItem = item_scene.instantiate()
		shop_item.update_item(item)
		grid.add_child(shop_item)
		shop_item.item_selected.connect(set_selected_item)
		items_dict[item.id] = shop_item
		
		if item == GameManager.game_data.hand_item:
			shop_item.eqipped = true
			set_selected_item(GameManager.game_data.hand_item)

	if selected_item == null:
		set_selected_item(items[0])

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
	
func set_selected_item(item: Item) -> void:
	selected_item = item
	
	if !selected_item:
		return
	
	var is_unblocked = GameManager.game_data.is_item_unblocked(item)
	
	if !is_unblocked:
		price_label.text = str(item.price)
		
		price_block.visible = true
		eqip_icon.visible = false
	else:
		price_block.visible = false
		eqip_icon.visible = true
		
	var shop_items = grid.get_children() as Array[ShopItem]
	
	for shop_item in shop_items:
		shop_item.selected = shop_item.item == item

func _on_button_button_down() -> void:
	var is_unblocked = GameManager.game_data.is_item_unblocked(selected_item)

	if is_unblocked:
		GameManager.game_data.set_hand_item(selected_item)
	elif GameManager.game_data.can_buy_item(selected_item):
		GameManager.game_data.buy_item(selected_item)
		price_block.visible = false
		eqip_icon.visible = true

		var shop_items = grid.get_children() as Array[ShopItem]
		
		for shop_item in shop_items:
			shop_item.eqipped = shop_item.item == selected_item

func _on_close() -> void:
	Input.action_press("open_shop")
	Input.action_release("open_shop")


func _on_next_button_button_down() -> void:
	GameManager._set_game_state(GameManager.GameState.LEVEL)
