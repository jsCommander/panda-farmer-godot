class_name LearningLanguageOption extends Button

# --- Signals ---

signal chosen(language_id: String)

# --- @onready ---

@onready var title: Label = %Title
@onready var selected_mark: TextureRect = %SelectedMark

# --- State ---

var _language_id: String = ""

# --- Lifecycle ---

func _ready() -> void:
	pressed.connect(_on_pressed)

# --- Handlers ---

func _on_pressed() -> void:
	chosen.emit(_language_id)

# --- Public ---

func configure(course: LearningCourse, selected: bool) -> void:
	_language_id = course.id
	title.text = course.title
	selected_mark.visible = selected
	set_pressed_no_signal(selected)
	accessibility_name = course.title
