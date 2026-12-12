@tool
class_name LevelAchievement extends HBoxContainer

# --- Exports ---

@export var value: Constants.LevelState = Constants.LevelState.UNLOCKED:
	set(amount):
		value = amount
		_refresh()
@export_range(16, 256) var icon_size: int = 40:
	set(pixels):
		icon_size = pixels
		_refresh()
@export var show_text: bool = false:
	set(enabled):
		show_text = enabled
		_refresh()


# --- @onready ---

@onready var trophy: TextureRect = %Trophy
@onready var check: Label = %Check
@onready var caption: Label = %Caption

# --- Lifecycle ---

func _ready() -> void:
	_refresh()


# --- Private ---

func _refresh() -> void:
	if not is_instance_valid(trophy) or not is_instance_valid(check) or not is_instance_valid(caption):
		return
	trophy.custom_minimum_size = Vector2.ONE * icon_size
	trophy.visible = value == Constants.LevelState.GOLD
	check.custom_minimum_size = Vector2.ONE * icon_size
	check.add_theme_font_size_override("font_size", icon_size)
	check.visible = value == Constants.LevelState.COMPLETED
	match value:
		Constants.LevelState.LOCKED:
			caption.text = "Закрыт"
		Constants.LevelState.UNLOCKED:
			caption.text = "Не пройден"
		Constants.LevelState.COMPLETED, Constants.LevelState.GOLD:
			caption.text = "Пройден"
	caption.visible = show_text and value != Constants.LevelState.GOLD
	accessibility_name = "Пройден на золото" if value == Constants.LevelState.GOLD else caption.text
