class_name UIAlert extends PanelContainer

# --- Enums ---

enum Kind { SUCCESS, WARNING, ERROR, INFO }

# --- Constants ---

const STYLES: Array[StringName] = [&"success", &"warning", &"error", &"info"]

# --- Exports ---

@export var icon_texture: Texture2D

# --- @onready ---

@onready var icon: TextureRect = %Icon
@onready var title_label: Label = %AlertTitle
@onready var message_label: Label = %AlertMessage

# --- State ---

var kind: Kind = Kind.SUCCESS
var title: String = ""
var message: String = ""

# --- Lifecycle ---

func _ready() -> void:
	icon.texture = icon_texture
	icon.visible = icon_texture != null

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
