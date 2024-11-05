extends PanelContainer

class_name ShopItem

@onready var item_texture: TextureRect = %ItemTexture
@onready var eqip_icon: TextureRect = %EqipIcon

signal item_clicked(item: Item)

var game_manager: GameManager
var item: Item
var selected = false

func _ready():
	game_manager = ServiceLocator.get_service(ServiceLocator.Type.GAME_MANAGER)
	game_manager.game_data.item_bought.connect(_update_item_modulate)
	game_manager.game_data.item_equiped.connect(_update_equiped_icon)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == 1:
			Logger.log("ShopItem", "item clicked: %s" % item.id)
			item_clicked.emit(item)

func set_item(_item: Item):
	self.item = _item
	item_texture.texture = _item.texture
	_update_item_modulate(_item)
	_update_equiped_icon(_item)
	Logger.log("ShopItem", "set item: %s" % _item.id)

func set_selected(value: bool):
	selected = value
	var theme_variation = "" if !selected else "PanelSelected"
	self.set_theme_type_variation(theme_variation)

func _update_item_modulate(_item: Item) -> void:
	item_texture.modulate = Color(1, 1, 1, 1) if game_manager.is_item_bought(item) else Color.BLACK

func _update_equiped_icon(_item: Item) -> void:
	eqip_icon.visible = game_manager.is_equiped_item(item)
