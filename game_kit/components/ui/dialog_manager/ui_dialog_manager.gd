class_name DialogManager extends CanvasLayer

# --- @onready ---

@onready var _dynamic_root: Control = %DialogRoot

# --- State ---

var is_open: bool = false
var current_dialog: BaseDialog
var dialog_root: Control:
	get:
		return current_dialog.get_parent() as Control if current_dialog != null else _dynamic_root
var _previous_pause: bool = false
var _pause_game: bool = false
var _previous_focus: Control


# --- Lifecycle ---

func _ready() -> void:
	hide()


func _exit_tree() -> void:
	if is_open and _pause_game:
		get_tree().paused = _previous_pause

# --- Handlers ---


func _on_dialog_finished(_result: Dictionary) -> void:
	var dialog: BaseDialog = current_dialog
	current_dialog = null
	is_open = false
	hide()
	# Remove it before resuming or allowing another modal to open this frame.
	if dialog.get_parent() == _dynamic_root:
		_dynamic_root.remove_child(dialog)
		dialog.queue_free()
	else:
		dialog.hide()
	if _pause_game:
		get_tree().paused = _previous_pause
	_pause_game = false
	if is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree():
		_previous_focus.grab_focus()
	_previous_focus = null


# --- Public ---

func close_dialog(result: Dictionary = {}) -> void:
	if is_open:
		current_dialog.close_dialog(result)


func open_dialog(scene: PackedScene, data: Dictionary, pause_game: bool = false) -> Signal:
	if is_open:
		return current_dialog.finished
	var dialog: BaseDialog = scene.instantiate()
	return _open(dialog, data, pause_game)


func open_existing(dialog: BaseDialog, data: Dictionary, pause_game: bool = false) -> Signal:
	if is_open:
		return current_dialog.finished
	assert(is_ancestor_of(dialog) and dialog.get_parent() is Control, "Place permanent dialogs in a Control under their DialogManager.")
	return _open(dialog, data, pause_game)

# --- Private ---

func _open(dialog: BaseDialog, data: Dictionary, pause_game: bool) -> Signal:
	current_dialog = dialog
	is_open = true
	_previous_pause = get_tree().paused
	_pause_game = pause_game
	_previous_focus = get_viewport().gui_get_focus_owner()
	dialog.finished.connect(_on_dialog_finished, CONNECT_ONE_SHOT)
	show()
	if not dialog.is_inside_tree():
		_dynamic_root.add_child(dialog)
	dialog.present(data)
	if pause_game:
		get_tree().paused = true
	return dialog.finished
