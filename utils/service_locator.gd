extends Node

const service_name = "ServiceLocator"

enum Type {
	GAME_MANAGER,
	PANDA,
	LOGGER,
}

var registry = {}

func get_service(type: Type):
	if not registry.has(type):
		Logger.log_error(service_name, "service not found: %s" % Utils.get_enum_key_name(Type, type))
		return null

	return registry[type]

func set_service(type: Type, instance):
	registry[type] = instance
	Logger.log(service_name, "set service: %s" % Utils.get_enum_key_name(Type, type))
