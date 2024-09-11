extends MarginContainer

class_name ShopItem

signal item_selected(item: Item)

var item: Item

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.

func update_item(item: Item):
	self.item = item
	$TextureRect.texture = item.texture

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass


func _on_texture_rect_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == 1:
			item_selected.emit(item)
