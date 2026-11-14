extends Node2D

@onready var rig: PandaRig = $PandaRig
var _travel: Tween
var _step: Tween


func place(point: Vector2) -> void:
	_stop()
	position = point + Vector2(-42, -3)


func travel(points: Array[Vector2], arrived: Callable) -> void:
	_stop()
	if points.is_empty():
		arrived.call()
		return
	_step = create_tween().set_loops()
	_step.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_step.tween_property(rig, "position:y", -180.0, 0.12)
	_step.tween_property(rig, "position:y", -160.0, 0.12)
	_travel = create_tween()
	var previous: Vector2 = position
	var total_distance: float = 0.0
	for point: Vector2 in points:
		total_distance += previous.distance_to(point + Vector2(-42, -3))
		previous = point + Vector2(-42, -3)
	# Even a trip across the whole island stays short.
	var speed: float = maxf(650.0, total_distance / 2.0)
	previous = position
	for point: Vector2 in points:
		var destination: Vector2 = point + Vector2(-42, -3)
		_travel.tween_property(self, "position", destination, maxf(0.06, previous.distance_to(destination) / speed))
		previous = destination
	_travel.tween_callback(func() -> void:
		_step.kill()
		rig.position.y = -160.0
		arrived.call())


func _stop() -> void:
	if _travel != null:
		_travel.kill()
	if _step != null:
		_step.kill()
	if is_instance_valid(rig):
		rig.position.y = -160.0
