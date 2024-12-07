class_name BaseEventBus extends Node

const logger_name := "EventBus"

var _queue := []
var _handlers := {}

func _ready():
	Utils.log_info(logger_name, "initialized")

func _process(_delta: float):
	# Clone the queue to avoid new events being added while processing
	var queue_clone = _queue.duplicate()
	_queue.clear()
	
	while not queue_clone.is_empty():
		var event = queue_clone.pop_front()

		Utils.log_info(logger_name, "popped event '%s'" % event.name)

		if not _handlers.has(event.type):
			Utils.log_warn(logger_name, "No handlers for event '%s'" % event.name)
			continue

		var live_handlers = []

		for handler in _handlers[event.type]:
			var is_dead = !handler.callback.is_valid()

			if is_dead:
				Utils.log_debug(logger_name, "Removed dead handler from '%s'" % handler.subscriber_name)
				continue

			handler.callback.call(event.data)
			live_handlers.append(handler)

			Utils.log_debug(logger_name, "%s handled event '%s'" % [handler.subscriber_name, event.name])

		_handlers[event.type] = live_handlers

func subscribe(type: int, callback: Callable, subscriber_name: String):
	if not _handlers.has(type):
		_handlers[type] = []

	var handler = Handler.new(callback, subscriber_name)

	_handlers[type].append(handler)

	Utils.log_info(logger_name, "%s subscribed to event '%s'" % [subscriber_name, _get_event_name(type)])

func push(type: int, data: Resource, sender: String):
	var event = Event.new()
	event.type = type
	event.name = _get_event_name(type)
	event.data = data
	event.sender = sender
	event.timestamp = Utils.get_timestamp()

	_queue.append(event)

	Utils.log_info(logger_name, "%s pushed event '%s'" % [sender, event.name])

func _get_event_name(type: int) -> String:
	return str(type)

class Event extends Resource:
	@export var type: int
	@export var name: String
	@export var data: Resource
	@export var sender: String
	@export var timestamp: String = Utils.get_timestamp()

class Handler extends RefCounted:
	var callback: Callable
	var subscriber_name: String

	func _init(_callback: Callable, _subscriber_name: String):
		self.callback = _callback
		self.subscriber_name = _subscriber_name
