class_name SceneLoadingDialog extends BaseDialog

# --- @onready ---

@onready var progress_view: StartupProgressView = %ProgressView
@onready var title_label: LoadingTitle = %Title

# --- State ---

var _failure_message: String

# --- Lifecycle ---

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()

# --- Handlers ---

func _on_load_finished(result: GameSceneLoader.Result) -> void:
	if result.error == OK:
		close_dialog({"level_init": result.level_init})
		return
	progress_view.show_failure(_failure_message)
	progress_view.retry_button.hide()

# --- Public ---

func set_data(data: Dictionary) -> void:
	var loader: GameSceneLoader = data["loader"]
	var level: BaseGameData = data["level"]
	_failure_message = data["failure_message"]
	title_label.set_title(data["title"])
	get_viewport().gui_release_focus()
	add_child(loader)
	loader.progress.connect(progress_view.present_progress)
	loader.finished.connect(_on_load_finished)
	loader.load_level(level)
