extends Node

# --- State ---

var _services: Dictionary[StringName, Node] = {}

# --- Public ---

func register(id: StringName, service: Node) -> void:
	assert(not id.is_empty() and is_instance_valid(service), "Registration needs a service ID and a live node.")
	assert(not _services.has(id), "Service '%s' was already registered." % id)
	_services[id] = service


func require(id: StringName) -> Node:
	var service: Node = _services.get(id)
	assert(is_instance_valid(service), "Service '%s' must be registered before use." % id)
	return service
