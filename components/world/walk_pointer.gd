extends RefCounted

# --- Constants ---

const HOLD_MS: int = 170
const DEAD_ZONE: float = 0.32

# --- State ---

var _start: int = -1
var _pressed_at: Vector2

# --- Public ---

func press(screen: Vector2) -> void:
	_start = Time.get_ticks_msec()
	_pressed_at = screen


func cancel() -> void:
	_start = -1


func held(screen: Vector2) -> bool:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		cancel()
	if _start < 0:
		return false
	if screen.distance_to(_pressed_at) > 10:
		_start = 0
	return Time.get_ticks_msec() - _start >= HOLD_MS


func direction(camera: Camera3D, screen: Vector2, feet: Vector3) -> Vector2:
	var ray: Vector3 = camera.project_ray_normal(screen)
	var origin: Vector3 = camera.project_ray_origin(screen)
	var offset: Vector3 = origin + ray * ((feet.y - origin.y) / minf(ray.y, -0.01)) - feet
	var movement: Vector2 = Vector2(offset.x, offset.z)
	return movement.normalized() if movement.length() > DEAD_ZONE else Vector2.ZERO
