extends Node2D

@export var enabled: bool = true

@onready var logger_container: PanelContainer = %LoggerContainer
@onready var log_label: Label = %Log

func _ready():
	logger_container.visible = false

func debug(component_name: String, message: String):
	var log_message = get_log_message("DEBUG", component_name, message)
	add_log_message(log_message)
	print(log_message)

func info(component_name: String, message: String):
	var log_message = get_log_message("INFO", component_name, message)
	add_log_message(log_message)
	print(log_message)

func warn(component_name: String, message: String):
	var log_message = get_log_message("WARN", component_name, message)
	add_log_message(log_message)
	print(log_message)
	push_warning(log_message)

func error(component_name: String, message: String):
	var log_message = get_log_message("ERROR", component_name, message)
	add_log_message(log_message)
	printerr(log_message)
	push_error(log_message)

func add_log_message(log_message: String):
	log_label.text += log_message + "\n"

func get_log_message(type: String, component_name: String, message: String) -> String:
	var timestamp = Utils.get_timestamp()
	return "[%s] [%s] (%s) %s" % [timestamp, type, component_name, message]

func toggle_log_visibility():
	logger_container.visible = !logger_container.visible
