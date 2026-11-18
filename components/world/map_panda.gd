@tool
class_name MapPanda extends Node2D

# --- Signals ---

signal arrived
signal stepped
signal landed

# --- Exports ---

# Time grows with the square root of distance, rather than a fixed walking speed.
@export_range(0.1, 3.0) var travel_duration: float = 0.5
@export_range(0.1, 3.0) var max_travel_duration: float = 1.0
@export_range(1.0, 10000.0) var reference_travel_distance: float = 600.0
# --- @onready ---

@onready var rig: PandaRig = %PandaRig

# --- State ---
## Index of the current segment in the coordinate path supplied to travel().
var current_segment: int = 0
var _rest_position: Vector2
var _travel: Tween
var _step: Tween


# --- Lifecycle ---

func _ready() -> void:
	# Use the middle of the feet as the map anchor, not the body's artwork origin.
	# This adjustment belongs only to the map, leaving battle/shop rigs unchanged.
	_rest_position = rig.position - rig.transform * rig.standing_point()
	rig.position = _rest_position


# --- Public ---

func place(point: Vector2) -> void:
	_stop()
	position = point


func travel(points: Array[Vector2]) -> void:
	_stop()
	current_segment = 0
	if points.is_empty():
		arrived.emit()
		return
	var previous: Vector2 = position
	var total_distance: float = 0.0
	var route: Array[Vector2] = [position]
	var distances: Array[float] = [0.0]
	for point: Vector2 in points:
		total_distance += previous.distance_to(point)
		route.append(point)
		distances.append(total_distance)
		previous = point
	if is_zero_approx(total_distance):
		_stop()
		arrived.emit()
		return
	_step = create_tween().set_loops()
	_step.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_step.tween_property(rig, "position:y", _rest_position.y - 20.0, 0.12)
	_step.tween_property(rig, "position:y", _rest_position.y, 0.12)
	_step.tween_callback(stepped.emit)
	_travel = create_tween()
	var total_duration: float = clampf(travel_duration * sqrt(total_distance / reference_travel_distance), travel_duration, max_travel_duration)
	# Ease the entire trip, not each leg: intermediate markers never cause a stop.
	_travel.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_travel.tween_method(_move_along_route.bind(route, distances), 0.0, total_distance, total_duration)
	_travel.tween_callback(func() -> void:
		_step.kill()
		rig.position = _rest_position
		landed.emit()
		arrived.emit())


# --- Private ---

func _stop() -> void:
	if _travel != null:
		_travel.kill()
	if _step != null:
		_step.kill()
	if is_instance_valid(rig):
		rig.position = _rest_position


func _move_along_route(distance: float, route: Array[Vector2], distances: Array[float]) -> void:
	for index: int in range(1, route.size()):
		var segment_length: float = distances[index] - distances[index - 1]
		if distance <= distances[index] and segment_length > 0.0:
			current_segment = index - 1
			position = route[index - 1].lerp(route[index], (distance - distances[index - 1]) / segment_length)
			return
	current_segment = route.size() - 2
	position = route.back()
