class_name MapCamera extends CameraMan

# --- Constants ---

const MIN_BROWSE_ZOOM: float = 0.5
const MAX_BROWSE_ZOOM: float = 1.0
const BROWSE_ZOOM_STEP: float = 0.1

# --- Signals ---

signal tapped(point: Vector2)
signal browsing_started
signal zoom_availability_changed(can_zoom_out: bool, can_zoom_in: bool)

# --- Exports ---

@export var world_size: Vector2 = Vector2(4300, 2600)
@export var drag_threshold: float = 16.0
@export_range(16.0, 512.0) var scroll_step: float = 120.0

# --- State ---

var _pointer_down: bool = false
var _dragging: bool = false
var _press_position: Vector2
var _last_position: Vector2
var _map_touches: Dictionary[int, Vector2] = {}
var _pinching: bool = false


# --- Lifecycle ---

func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		cancel_input()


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
	_pointer_down = false
	_dragging = false


func cancel_input() -> void:
	cancel_pointer()
	_map_touches.clear()
	_pinching = false


func step_zoom(direction: int) -> void:
	_zoom_at(zoom.x + direction * BROWSE_ZOOM_STEP, get_viewport_rect().get_center())


func handle_input(event: InputEvent, over_ui: bool) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if event.device != InputEvent.DEVICE_ID_EMULATION and _handle_touch(event, over_ui):
			get_viewport().set_input_as_handled()
		return
	if _pinching and event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		# The remaining finger must not turn a pinch into a tap or an extra drag.
		get_viewport().set_input_as_handled()
		return
	if over_ui and not _pointer_down:
		return
	# Mouse input also handles single-finger taps and swipes through touch emulation.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pointer_down = true
			_dragging = false
			_press_position = event.position
			_last_position = event.position
		elif _pointer_down:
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
	elif event is InputEventMouseMotion and _pointer_down:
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
			cancel_pointer()
			var amount: float = maxf(0.0, event.factor)
			if (event.ctrl_pressed or event.meta_pressed) and direction.y != 0.0:
				_zoom_at(zoom.x - direction.y * BROWSE_ZOOM_STEP * amount, event.position)
			else:
				if event.shift_pressed:
					direction = Vector2(direction.y, direction.x)
				_pan(-direction * scroll_step * amount)
		get_viewport().set_input_as_handled()
	elif event is InputEventMagnifyGesture:
		cancel_pointer()
		_zoom_at(zoom.x * event.factor, event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventPanGesture:
		cancel_pointer()
		_pan(-event.delta * scroll_step)
		get_viewport().set_input_as_handled()


# --- Private ---

func _handle_touch(event: InputEvent, over_ui: bool) -> bool:
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled and not over_ui:
			_map_touches[event.index] = event.position
			if _map_touches.size() == 2:
				_pinching = true
				cancel_pointer()
			return true
		elif not event.pressed or event.canceled:
			var tracked: bool = _map_touches.erase(event.index)
			if _map_touches.is_empty():
				_pinching = false
			return tracked
	elif event is InputEventScreenDrag and _map_touches.has(event.index):
		var before: Vector2 = _map_touches[event.index]
		_map_touches[event.index] = event.position
		if _map_touches.size() >= 2:
			_pinch_drag(event.index, before, event.position)
		return true
	return false


func _pinch_drag(index: int, before: Vector2, after: Vector2) -> void:
	var fingers: Array[int] = []
	fingers.assign(_map_touches.keys())
	if index != fingers[0] and index != fingers[1]:
		return
	var other: Vector2 = _map_touches[fingers[1] if index == fingers[0] else fingers[0]]
	var previous_span: float = before.distance_to(other)
	if is_zero_approx(previous_span):
		return
	var factor: float = after.distance_to(other) / previous_span
	_zoom_at(zoom.x * factor, (before + other) * 0.5, (after - before) * 0.5)


func _zoom_at(requested: float, anchor: Vector2, movement: Vector2 = Vector2.ZERO) -> void:
	var target: float = clampf(requested, MIN_BROWSE_ZOOM, MAX_BROWSE_ZOOM)
	var changed: bool = not is_equal_approx(zoom.x, target)
	if not changed and movement.is_zero_approx():
		return
	cancel_pointer()
	set_idle()
	var before: Vector2 = get_canvas_transform().affine_inverse() * anchor
	zoom = Vector2.ONE * target
	force_update_scroll()
	var after: Vector2 = get_canvas_transform().affine_inverse() * (anchor + movement)
	position = _bounded(position + before - after)
	reset_smoothing()
	force_update_scroll()
	browsing_started.emit()
	if changed:
		zoom_availability_changed.emit(not is_equal_approx(target, MIN_BROWSE_ZOOM),
			not is_equal_approx(target, MAX_BROWSE_ZOOM))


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
