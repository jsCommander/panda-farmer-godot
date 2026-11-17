@tool
class_name StarRating extends HBoxContainer

@export_range(0, 3) var value: int = 0:
	set(amount):
		value = clampi(amount, 0, 3)
		_refresh()
@export_range(16, 64) var icon_size: int = 36:
	set(pixels):
		icon_size = pixels
		_refresh()


func _ready() -> void:
	_refresh()


func _refresh() -> void:
	if not is_node_ready():
		return
	for index: int in get_child_count():
		var star: TextureRect = get_child(index)
		star.custom_minimum_size = Vector2.ONE * icon_size
		star.modulate = Color.WHITE if index < value else Color(1, 1, 1, 0.2)
	tooltip_text = "%d / 3" % value
