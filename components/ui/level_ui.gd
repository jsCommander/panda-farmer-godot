class_name LevelUI extends CanvasLayer

# --- Signals ---

signal pause_requested

# --- @onready ---

@onready var dialog_manager: DialogManager = %DialogManager
@onready var menu_button: Button = %MenuButton
@onready var actions: HBoxContainer = %Actions

# --- Lifecycle ---

func _ready() -> void:
	menu_button.pressed.connect(pause_requested.emit)

# --- Public ---

func contains_pointer(point: Vector2) -> bool:
	return _contains_pointer(actions, point)


# --- Private ---

func _contains_pointer(control: Control, point: Vector2) -> bool:
	if not control.is_visible_in_tree():
		return false
	var local_point: Vector2 = control.get_global_transform_with_canvas().affine_inverse() * point
	return Rect2(Vector2.ZERO, control.size).has_point(local_point)
