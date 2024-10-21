extends Node

enum Type {
	GAME_MANAGER,
	PANDA,
	LOGGER,
}

var registry = {}

func get_service(type: Type):
	if not registry.has(type):
		printerr("Service not found: %s" % type)
		push_error("Service not found: %s" % type)
		return null

	return registry[type]

func set_service(type: Type, instance):
	registry[type] = instance
