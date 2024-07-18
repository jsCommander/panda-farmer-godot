extends Node

signal log_updated(log: String)

func _ready():
	name = "Logger"

func debug(message: String):
	_log("[DEBUG] " + message)

func info(message: String):
	_log("[INFO] " + message)

func error(message: String):
	_log("[ERROR] " + message)

func _log(message: String):
	print(message)
	log_updated.emit(message)
