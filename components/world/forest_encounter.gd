class_name ForestEncounter extends Sprite2D

# --- Constants ---

const REACH: float = 63.0
const CHASE_SPEED: float = 218.0
const RETURN_SPEED: float = 145.0
const LEASH: float = 290.0
const REPLAN_INTERVAL: float = 0.16

# --- Exports ---

@export var advanced: bool = false
@export var leader: ForestTrial.Kind = ForestTrial.Kind.STUMP
@export_range(80.0, 260.0) var aggro_radius: float = 165.0

# --- State ---

var _home: Vector2
var _rest_offset: Vector2
var _chasing: bool = false
var _waiting_for_space: bool = false
var _returning: bool = false
var _replan_left: float = 0.0
var _route: PackedVector2Array
var _waypoint: int = 0
var _stride: float = 0.0

# --- Lifecycle ---

func _ready() -> void:
	_home = global_position
	_rest_offset = offset

# --- Public ---

func advance(walker_position: Vector2, delta: float, find_route: Callable) -> bool:
	if not visible:
		return false
	var distance: float = global_position.distance_to(walker_position)
	if _waiting_for_space:
		if distance <= aggro_radius:
			return false
		_waiting_for_space = false
		_returning = true
	if _chasing and (distance > aggro_radius * 1.45 or _home.distance_to(walker_position) > LEASH):
		_chasing = false
		_returning = true
		_replan_left = 0.0
	if not _chasing and not _returning and distance <= aggro_radius:
		_chasing = true
		_replan_left = 0.0
	if not _chasing and not _returning:
		return false
	if _chasing and distance <= REACH:
		return true
	_replan_left -= delta
	if _replan_left <= 0.0:
		_replan_left = REPLAN_INTERVAL
		_route = find_route.call(global_position, walker_position if _chasing else _home)
		_waypoint = 0
	_move_route((CHASE_SPEED if _chasing else RETURN_SPEED) * delta)
	if _returning and global_position.distance_squared_to(_home) <= 4.0:
		_returning = false
		offset = _rest_offset
	return _chasing and is_near(walker_position)


func is_near(walker_position: Vector2) -> bool:
	return global_position.distance_squared_to(walker_position) <= REACH * REACH


func enter() -> void:
	_chasing = false
	_returning = false
	_waiting_for_space = true
	offset = _rest_offset


# --- Private ---

func _move_route(distance: float) -> void:
	var previous: Vector2 = global_position
	while _waypoint < _route.size() and distance > 0.0:
		var target: Vector2 = _route[_waypoint]
		if global_position.distance_squared_to(target) > distance * distance:
			global_position = global_position.move_toward(target, distance)
			break
		distance -= global_position.distance_to(target)
		global_position = target
		_waypoint += 1
	var movement: Vector2 = global_position - previous
	if movement.length_squared() < 0.001:
		offset = _rest_offset
		return
	if absf(movement.x) > 0.5:
		flip_h = movement.x > 0.0
	_stride = fmod(_stride + movement.length() * 0.095, TAU)
	offset.y = _rest_offset.y - absf(sin(_stride)) * 11.0 / absf(scale.y)
