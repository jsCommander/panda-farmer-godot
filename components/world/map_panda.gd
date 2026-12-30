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
var companion: BaseEnemyRig
var _pet: PetData
var _rest_position: Vector2
var _travel: Tween
var _step: Tween


# --- Lifecycle ---

func _ready() -> void:
	# Use the middle of the feet as the map anchor, not the body's artwork origin.
	_rest_position = rig.position - rig.transform * rig.standing_point()
	rig.position = _rest_position


# --- Public ---

func set_companion(selected: PetData) -> void:
	if _pet == selected:
		return
	if companion != null:
		remove_child(companion)
		companion.queue_free()
		companion = null
	_pet = selected
	if _pet != null:
		companion = _pet.actor.rig_scene.instantiate() as BaseEnemyRig
		add_child(companion)
		move_child(companion, 0)
		companion.configure(_pet.actor.body_parts, 0.34, true)
		_face_companion()
		if _travel != null and _travel.is_running():
			companion.set_running(true)


func place(point: Vector2) -> void:
	_stop()
	position = point


func face(right: bool) -> void:
	rig.transform.x = Vector2.RIGHT * (1.0 if right else -1.0) * rig.transform.x.length()
	_face_companion()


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
	rig.set_running(true)
	if companion != null:
		companion.set_running(true)
	_step = create_tween().set_loops()
	_step.tween_interval(0.30)
	_step.tween_callback(stepped.emit)
	_travel = create_tween()
	var total_duration: float = clampf(travel_duration * sqrt(total_distance / reference_travel_distance), travel_duration, max_travel_duration)
	# Ease the entire trip, not each leg: intermediate markers never cause a stop.
	_travel.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_travel.tween_method(_move_along_route.bind(route, distances), 0.0, total_distance, total_duration)
	_travel.tween_callback(func() -> void:
		_step.kill()
		rig.set_running(false)
		if companion != null:
			companion.set_running(false)
		rig.position = _rest_position
		landed.emit()
		arrived.emit())


# --- Private ---

func _face_companion() -> void:
	if companion != null:
		var direction: float = signf(rig.transform.x.x)
		companion.position = Vector2(-210.0 * direction, 18.0)
		companion.transform.x = Vector2.RIGHT * direction * companion.transform.x.length()


func _stop() -> void:
	if companion != null:
		companion.set_running(false)
	if _travel != null:
		_travel.kill()
	if _step != null:
		_step.kill()
	if is_instance_valid(rig):
		rig.set_running(false)
		rig.position = _rest_position


func _move_along_route(distance: float, route: Array[Vector2], distances: Array[float]) -> void:
	for index: int in range(1, route.size()):
		var segment_length: float = distances[index] - distances[index - 1]
		if distance <= distances[index] and segment_length > 0.0:
			current_segment = index - 1
			var horizontal: float = route[index].x - route[index - 1].x
			if not is_zero_approx(horizontal):
				face(horizontal > 0.0)
			position = route[index - 1].lerp(route[index], (distance - distances[index - 1]) / segment_length)
			return
	current_segment = route.size() - 2
	position = route.back()
