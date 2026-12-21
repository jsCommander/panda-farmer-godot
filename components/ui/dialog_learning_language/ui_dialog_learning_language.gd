class_name LearningLanguageDialog extends BaseDialog

# --- Constants ---

const OPTION: PackedScene = preload("res://components/ui/dialog_learning_language/ui_learning_language_option.tscn")

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var choices: VBoxContainer = %Choices
@onready var feedback: UIAlert = %Feedback
@onready var back_button: Button = %BackButton

# --- State ---

var buttons: Dictionary[String, LearningLanguageOption] = {}
var _selection: ButtonGroup = ButtonGroup.new()
var _selected_language: String = ""

# --- Lifecycle ---

func _ready() -> void:
	back_button.pressed.connect(_on_back_pressed)
	SB.learning_language_completed.connect(_on_language_completed)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		accept_event()
		_on_back_pressed()

# --- Handlers ---

func _on_language_pressed(language_id: String) -> void:
	if language_id == _selected_language:
		_on_back_pressed()
	else:
		SB.learning_language_requested.emit(language_id)


func _on_language_completed(error: String) -> void:
	if error.is_empty():
		close_dialog({"language_changed": true})
	else:
		for id: String in buttons:
			buttons[id].set_pressed_no_signal(id == _selected_language)
		feedback.configure(UIAlert.Kind.ERROR, "Не удалось сменить язык", error)


func _on_back_pressed() -> void:
	close_dialog({"back": true})

# --- Public ---

func set_data(data: Dictionary) -> void:
	_selected_language = data["learning_language"]
	var language_ids: Array[String] = []
	language_ids.assign(data["course_ids"])
	language_ids.sort()
	for id: String in language_ids:
		var course: LearningCourse = DR.course_by_id(id)
		var button: LearningLanguageOption = OPTION.instantiate()
		button.button_group = _selection
		choices.add_child(button)
		button.configure(course, id == _selected_language)
		button.chosen.connect(_on_language_pressed)
		buttons[course.id] = button
	buttons[_selected_language].grab_focus()
