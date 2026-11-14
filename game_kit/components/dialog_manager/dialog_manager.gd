class_name DialogManager extends CanvasLayer

# Same modal/pause contract as game-teamlead, with duplicate-open and cleanup guards.
@onready var dialog_root: Control = %DialogRoot
var is_open: bool = false
var _previous_pause: bool = false


func _ready() -> void:
	hide()


func open_dialog(scene: PackedScene, data: Dictionary, pause_game: bool = false) -> Signal:
	var dialog: BaseDialog = scene.instantiate()
	is_open = true
	_previous_pause = get_tree().paused
	show()
	dialog_root.add_child(dialog)
	dialog.set_data(data)
	dialog.finished.connect(func(_result: Dictionary) -> void:
		is_open = false
		hide()
		dialog.queue_free()
		if pause_game:
			get_tree().paused = _previous_pause
	, CONNECT_ONE_SHOT)
	if pause_game:
		get_tree().paused = true
	return dialog.finished


func _exit_tree() -> void:
	if is_open:
		get_tree().paused = _previous_pause
