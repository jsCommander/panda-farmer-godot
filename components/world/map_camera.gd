class_name MapCamera extends CameraMan

# --- Signals ---

signal tapped(point: Vector2)
signal browsing_started

# --- Exports ---

@export var world_size: Vector2 = Vector2(4300, 2600)
@export var drag_threshold: float = 16.0
@export_range(16.0, 512.0) var scroll_step: float = 120.0

# --- State ---

var pointer_down: bool = false
var _dragging: bool = false
var _press_position: Vector2
var _last_position: Vector2


# --- Lifecycle ---

func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		cancel_pointer()


# --- Public ---

func frame_island(bounds: Rect2) -> void:
	var available: Vector2 = get_viewport_rect().size / (bounds.size * 1.4)
	var framing_zoom: float = minf(1.05, minf(available.x, available.y))
	await move_view(bounds.get_center(), Vector2.ONE * framing_zoom)


func move_view(point: Vector2, target_zoom: Vector2) -> void:
	cancel_pointer()
	set_idle()
	var movement: Tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	movement.tween_property(self, "global_position", point, 0.85)
	movement.tween_property(self, "zoom", target_zoom, 0.85)
	await movement.finished
	reset_smoothing()
	force_update_scroll()


func snap_to_target() -> void:
	cancel_pointer()
	set_idle()
	var panda: Node2D = get_tree().get_first_node_in_group("map_panda") as Node2D
	if is_instance_valid(panda):
		global_position = panda.global_position + follow_target_offset
	reset_smoothing()
	force_update_scroll()


func cancel_pointer() -> void:
	pointer_down = false
	_dragging = false


func handle_input(event: InputEvent) -> void:
	# Primary touch is emulated as a mouse. Only a tap selects a destination;
	# dragging or scrolling browses the map without moving the panda.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			pointer_down = true
			_dragging = false
			_press_position = event.position
			_last_position = event.position
		elif pointer_down:
			var was_dragging: bool = _dragging
			var displacement: Vector2 = event.position - _press_position
			if was_dragging:
				_pan(event.position - _last_position)
			elif displacement.length() >= drag_threshold:
				_pan(displacement)
				was_dragging = true
			cancel_pointer()
			if not was_dragging:
				tapped.emit(get_canvas_transform().affine_inverse() * event.position)
		else:
			return # A press that began over UI must leave its release to the UI.
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and pointer_down:
		var displacement: Vector2 = event.position - _press_position
		if _dragging:
			_pan(event.position - _last_position)
		elif displacement.length() >= drag_threshold:
			_dragging = true
			_pan(displacement)
		_last_position = event.position
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index in [
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
		if event.pressed:
			var direction: Vector2 = Vector2.ZERO
			match event.button_index:
				MOUSE_BUTTON_WHEEL_UP: direction = Vector2.UP
				MOUSE_BUTTON_WHEEL_DOWN: direction = Vector2.DOWN
				MOUSE_BUTTON_WHEEL_LEFT: direction = Vector2.LEFT
				MOUSE_BUTTON_WHEEL_RIGHT: direction = Vector2.RIGHT
			if event.shift_pressed:
				direction = Vector2(direction.y, direction.x)
			cancel_pointer()
			_pan(-direction * scroll_step * maxf(0.0, event.factor))
		get_viewport().set_input_as_handled()
	elif event is InputEventPanGesture:
		cancel_pointer()
		_pan(-event.delta * scroll_step)
		get_viewport().set_input_as_handled()


# --- Private ---

func _pan(displacement: Vector2) -> void:
	if displacement.is_zero_approx():
		return
	set_idle()
	browsing_started.emit()
	position = _bounded(position - displacement / zoom)
	reset_smoothing()
	force_update_scroll()


func _bounded(point: Vector2) -> Vector2:
	return point.clamp(Vector2.ZERO, world_size)
