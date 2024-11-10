extends PanelContainer

class_name ShopItem

const logger_name = "ShopItem"

@onready var item_texture: TextureRect = %ItemTexture
@onready var eqip_icon: TextureRect = %EqipIcon

signal item_clicked(item: Item)

var item: Item
var selected = false

func _ready():
	GM.item_bought.connect(func(_item: Item): _update_item_modulate())
	GM.equiped_items_changed.connect(func(_items_dict: Dictionary): _update_equiped_icon())

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == 1:
			Logger.debug(logger_name, "item clicked: %s" % item.id)
			item_clicked.emit(item)

func set_item(_item: Item):
	self.item = _item
	item_texture.texture = _item.texture
	_update_item_modulate()
	_update_equiped_icon()
	Logger.debug(logger_name, "set item: %s" % _item.id)

func set_selected(value: bool):
	selected = value
	var theme_variation = "" if !selected else "PanelSelected"
	self.set_theme_type_variation(theme_variation)

func _update_item_modulate() -> void:
	item_texture.modulate = Color(1, 1, 1, 1) if GM.is_item_bought(item) else Color.BLACK

func _update_equiped_icon() -> void:
	eqip_icon.visible = GM.is_equiped_item(item)
