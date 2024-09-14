extends PanelContainer

class_name ShopItem

@export var selected := false
@export var eqipped := false

signal item_selected(item: Item)

var item: Item

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.
	
func _process(delta: float) -> void:
	var theme_variation = "BorderlessPanel" if !selected else "SelectedPanel"
	self.set_theme_type_variation(theme_variation)
	
	$EqipSprite.visible = eqipped 


func update_item(item: Item):
	self.item = item
	$ItemTexture.texture = item.texture

func _on_texture_rect_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == 1:
			item_selected.emit(item)
