extends Node

signal log_updated(log: String)

func log(component_name: String, message: String):
	var timestamp = Utils.get_timestamp()
	var log_message = "[%s] (%s) %s" % [timestamp, component_name, message]
	print(log_message)
	log_updated.emit(log_message)

func log_error(component_name: String, message: String):
	var timestamp = Utils.get_timestamp()
	var log_message = "[%s] (%s) %s" % [timestamp, component_name, message]
	printerr(log_message)
