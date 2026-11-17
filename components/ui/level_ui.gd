class_name LevelUI extends CanvasLayer

signal pause_requested

@onready var dialog_manager: DialogManager = %DialogManager
@onready var menu_button: Button = %MenuButton


func _ready() -> void:
	menu_button.pressed.connect(pause_requested.emit)


func set_battle_mode(enabled: bool) -> void:
	menu_button.visible = enabled
