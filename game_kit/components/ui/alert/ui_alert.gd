class_name UIAlert extends PanelContainer

# --- Enums ---

enum Kind { SUCCESS, WARNING, ERROR }

# --- Constants ---

const STYLES: Array[StringName] = [&"success", &"warning", &"error"]

# --- @onready ---

@onready var title_label: Label = %AlertTitle
@onready var message_label: Label = %AlertMessage

# --- State ---

var kind: Kind = Kind.SUCCESS
var title: String = ""
var message: String = ""

# --- Public ---

func configure(severity: Kind, heading: String, detail: String = "") -> void:
	kind = severity
	title = heading
	message = detail
	title_label.text = title
	message_label.text = message
	message_label.visible = not message.is_empty()
	add_theme_stylebox_override("panel", get_theme_stylebox(STYLES[kind], &"UIAlert"))
	accessibility_name = title
	accessibility_description = message
	show()
