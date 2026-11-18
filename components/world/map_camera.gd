class_name MapCamera extends Camera2D

# --- Signals ---

signal tapped(point: Vector2)

# --- Exports ---

@export var world_size: Vector2 = Vector2(4300, 2600)
@export var drag_threshold: float = 16.0
@export var follow_offset: Vector2 = Vector2(0, -140)
# --- State ---

var target: Node2D
var route_neighbors: Array[Vector2] = []
var pointer_down: bool = false
var _dragging: bool = false
var _press_position: Vector2


# --- Lifecycle ---

func _process(_delta: float) -> void:
	if is_instance_valid(target):
		position = _follow_position()


# --- Public ---

func snap_to_target() -> void:
	if is_instance_valid(target):
		position = _follow_position()
	reset_smoothing()
	force_update_scroll()


func cancel_pointer() -> void:
	pointer_down = false
	_dragging = false


func handle_input(event: InputEvent) -> void:
	# Primary touch is emulated as a mouse. Only taps select destinations; drags,
	# the wheel and trackpad gestures never move the camera or select a marker.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			pointer_down = true
			_dragging = false
			_press_position = event.position
		elif pointer_down:
			pointer_down = false
			if not _dragging and event.position.distance_to(_press_position) < drag_threshold:
				tapped.emit(get_canvas_transform().affine_inverse() * event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and pointer_down:
		if not _dragging and event.position.distance_to(_press_position) >= drag_threshold:
			_dragging = true
		get_viewport().set_input_as_handled()


# --- Private ---

func _follow_position() -> Vector2:
	var point: Vector2 = target.global_position + follow_offset
	var bounds: Rect2 = Rect2(target.global_position, Vector2.ZERO)
	for neighbor: Vector2 in route_neighbors:
		bounds = bounds.expand(neighbor)
	var half: Vector2 = get_viewport_rect().size / zoom * 0.5
	# With no manual scrolling, adjacent route points must remain reachable. Keep
	# their touch areas inside the screen and below the persistent top HUD.
	var minimum: Vector2 = bounds.end - half + Vector2(80, 120) / zoom
	var maximum: Vector2 = bounds.position + half - Vector2(80, 210) / zoom
	if minimum.x <= maximum.x:
		point.x = clampf(point.x, minimum.x, maximum.x)
	if minimum.y <= maximum.y:
		point.y = clampf(point.y, minimum.y, maximum.y)
	return _bounded(point)


func _bounded(point: Vector2) -> Vector2:
	var half: Vector2 = get_viewport_rect().size / zoom * 0.5
	return Vector2(clampf(point.x, half.x, maxf(half.x, world_size.x - half.x)),
		clampf(point.y, half.y, maxf(half.y, world_size.y - half.y)))
