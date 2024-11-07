extends RefCounted

class_name Logger

static var show_debug_logs: bool = true

static func debug(component_name: String, message: String):
	var log_message = get_log_message(component_name, message)

	if show_debug_logs:
		print(log_message)

static func info(component_name: String, message: String):
	var log_message = get_log_message(component_name, message)
	print(log_message)

static func warn(component_name: String, message: String):
	var log_message = get_log_message(component_name, message)
	print(log_message)
	push_warning(log_message)

static func error(component_name: String, message: String):
	var log_message = get_log_message(component_name, message)
	printerr(log_message)
	push_error(log_message)

static func get_log_message(component_name: String, message: String) -> String:
	var timestamp = Utils.get_timestamp()
	return "[%s] (%s) %s" % [timestamp, component_name, message]
