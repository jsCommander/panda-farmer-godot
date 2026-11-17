@tool
extends Node2D

@export_range(0.1, 3.0) var travel_duration: float = 0.3
@onready var rig: PandaRig = $PandaRig
var _rest_position: Vector2
var _travel: Tween
var _step: Tween


func _ready() -> void:
	# Use the middle of the feet as the map anchor, not the body's artwork origin.
	# This adjustment belongs only to the map, leaving battle/shop rigs unchanged.
	var left_leg: Sprite2D = rig.get_node("LeftLeg")
	var right_leg: Sprite2D = rig.get_node("RightLeg")
	var feet: Rect2 = (left_leg.transform * left_leg.get_rect()).merge(
		right_leg.transform * right_leg.get_rect())
	var standing_point: Vector2 = Vector2(feet.get_center().x, feet.end.y)
	_rest_position = rig.position - rig.transform * standing_point
	rig.position = _rest_position


func place(point: Vector2) -> void:
	_stop()
	position = point


func travel(points: Array[Vector2], arrived: Callable) -> void:
	_stop()
	if points.is_empty():
		arrived.call()
		return
	_step = create_tween().set_loops()
	_step.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_step.tween_property(rig, "position:y", _rest_position.y - 20.0, 0.12)
	_step.tween_property(rig, "position:y", _rest_position.y, 0.12)
	_travel = create_tween()
	var previous: Vector2 = position
	var total_distance: float = 0.0
	for point: Vector2 in points:
		total_distance += previous.distance_to(point)
		previous = point
	if is_zero_approx(total_distance):
		_stop()
		arrived.call()
		return
	previous = position
	for point: Vector2 in points:
		var destination: Vector2 = point
		var duration: float = travel_duration * previous.distance_to(destination) / total_distance
		if duration > 0.0:
			_travel.tween_property(self, "position", destination, duration)
		previous = destination
	_travel.tween_callback(func() -> void:
		_step.kill()
		rig.position = _rest_position
		arrived.call())


func _stop() -> void:
	if _travel != null:
		_travel.kill()
	if _step != null:
		_step.kill()
	if is_instance_valid(rig):
		rig.position = _rest_position
