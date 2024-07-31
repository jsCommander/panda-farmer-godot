extends Control

@export var max_lines := 10
@onready var log_label := $Log

func _ready():
	if Globals.debug_mode:
		visible = true
	else:
		visible = false

func set_text(text: String):
	log_label.text = text

func add_line(line: String):
	var lines = _get_lines(log_label.text)

	if lines.size() > max_lines:
		lines.pop_front()

	var text = "\n".join(lines)

	log_label.text = text + "\n" + line

func _get_lines(text: String) -> Array:
	if !text:
		return []
		
	var lines = text.split("\n", false)

	return lines
