@tool
class_name StarRating extends HBoxContainer

# --- Exports ---

@export_range(0, 3) var value: int = 0:
	set(amount):
		value = clampi(amount, 0, 3)
		_refresh()
@export_range(16, 64) var icon_size: int = 36:
	set(pixels):
		icon_size = pixels
		_refresh()
@export var show_unearned: bool = true:
	set(enabled):
		show_unearned = enabled
		_refresh()


# --- @onready ---

@onready var stars: Array[TextureRect] = [%Star1, %Star2, %Star3]

# --- Lifecycle ---

func _ready() -> void:
	_refresh()


# --- Private ---

func _refresh() -> void:
	if stars.is_empty():
		return
	for index: int in stars.size():
		var star: TextureRect = stars[index]
		if not is_instance_valid(star):
			continue
		star.custom_minimum_size = Vector2.ONE * icon_size
		star.visible = show_unearned or index < value
		star.modulate = Color.WHITE if index < value else Color(1, 1, 1, 0.2)
	tooltip_text = "%d / 3" % value
