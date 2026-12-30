class_name IslandCompass extends Button

# --- Constants ---

const DIAL: Texture2D = preload("res://assets/images/places/compass.png")
const POINTER: Texture2D = preload("res://assets/images/places/pointer.png")
const STORE: Texture2D = preload("res://assets/images/places/storehouse.png")
const SMITH: Texture2D = preload("res://assets/images/places/smithhouse.png")
const BOAT: Texture2D = preload("res://assets/images/workshop/skiff.png")
const CENTER: Vector2 = Vector2(0, -12)
const SPAN: float = 86.0
const SMALL: float = 300.0
const LARGE: float = 910.0

# --- Signals ---

signal destination(point: Vector2)
signal expanded_changed(value: bool)

# --- State ---

var expanded: bool = false
var _grid: IslandGrid
var _rotation: float
var _player: Vector2
var _heading: float
var _monsters: Array[Vector2]
var _boss: Texture2D
var _defeated: Array[bool] = []
var _selected: Vector2
var _pins: Dictionary[Vector2, Texture2D] = {}
var _center: Vector2 = CENTER
var _span: float = SPAN

# --- Lifecycle ---

func _ready() -> void:
	pressed.connect(_on_pressed)
	resized.connect(queue_redraw)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_selected = event.position
	elif event is InputEventScreenTouch and event.pressed:
		_selected = event.position


func _draw() -> void:
	if _grid == null and _pins.is_empty():
		return
	var scale_factor: float = size.x / SPAN
	draw_set_transform(size * 0.5, _rotation)
	draw_texture_rect(DIAL, Rect2(-size * 0.5, size), false)
	draw_set_transform(Vector2.ZERO)
	if not _pins.is_empty():
		for point: Vector2 in _pins:
			_pin(_pins[point], point)
		_draw_pointer()
		return
	for cell: Vector2i in _grid.land:
		draw_circle(project(cell), scale_factor * 0.85, Color("59744a"))
	for cell: Vector2i in _grid.paths:
		draw_circle(project(cell), scale_factor * 0.86, Color("f5d490"))
	for cell: Vector2i in _grid.trails:
		draw_circle(project(cell), scale_factor * 0.66, Color("c48e54"))
	for i: int in _monsters.size():
		if _defeated[i]:
			continue
		var point: Vector2 = _monsters[i]
		if _grid.locked and i < CampaignData.LIEUTENANTS:
			_pin(preload("res://assets/images/icons/rough/guardian_key.png"), point)
			continue
		if _grid.locked and i == _monsters.size() - 1:
			continue
		draw_circle(project(point), scale_factor * 1.15, Color("462123"))
		draw_circle(project(point), scale_factor * 0.82, Color("e85137"))
	if _grid.locked:
		_pin(preload("res://assets/images/icons/rough/lock.png"), _grid.gate)
	elif not _monsters.is_empty() and not _defeated.back():
		draw_circle(project(_monsters.back()), scale_factor * 3.2, Color("ffbe38"))
		_pin(_boss, _monsters.back())
	_pin(STORE, IslandScenery.MERCHANT)
	_pin(SMITH, IslandScenery.FORGE)
	_pin(BOAT, IslandScenery.PORT)
	_pin(IslandScenery.FIRE, IslandScenery.CAMP)
	_draw_pointer()


# --- Handlers ---

func _on_pressed() -> void:
	if not expanded:
		expand(true)
		return
	var delta: Vector2 = (_selected - size * 0.5).rotated(-_rotation) / size.x
	var point: Vector2 = _center + delta * _span
	if not _pins.is_empty():
		point = delta * delta.length() * _span / 0.4
	elif _grid.locked:
		for i: int in CampaignData.LIEUTENANTS:
			if not _defeated[i] and point.distance_to(_monsters[i]) < 3.8:
				point = _monsters[i]
				break
	expand(false)
	destination.emit(point)

# --- Public ---

func show_places(pins: Dictionary[Vector2, Texture2D], span: float) -> void:
	_pins = pins
	_center = Vector2.ZERO
	_span = span
	expand(false)


func configure(grid: IslandGrid, yaw: float, monsters: Array[Vector2], zone: ZoneData, campaign: CampaignData) -> void:
	_boss = zone.levels.back().opponent(0).texture
	_defeated.clear()
	for level: CampaignLevelData in zone.levels:
		_defeated.append(campaign.level_state(level.id) >= Constants.LevelState.COMPLETED)
	_grid = grid
	_rotation = yaw
	_monsters = monsters
	expand(false)


func track(location: Vector2, heading: float) -> void:
	_player = location
	_heading = heading
	queue_redraw()


func project(point: Vector2) -> Vector2:
	if not _pins.is_empty():
		return size * 0.5 + point.normalized() * sqrt(0.4 * point.length() / _span) * size.x
	return size * 0.5 + (point - _center).rotated(_rotation) * (size.x / _span)


func expand(value: bool) -> void:
	expanded = value
	expanded_changed.emit(value)
	set_anchors_preset(Control.PRESET_CENTER if value else Control.PRESET_BOTTOM_RIGHT)
	offset_left = -LARGE * 0.5 if value else -SMALL - 26
	offset_right = LARGE * 0.5 if value else -26
	offset_top = offset_left
	offset_bottom = offset_right
	accessibility_name = "Нажми на место, чтобы идти" if value else "Открыть мини-карту"
	queue_redraw()

# --- Private ---

func _draw_pointer() -> void:
	draw_set_transform(project(_player), _rotation + _heading)
	var width: float = size.x * (0.085 if _pins.is_empty() else 0.059)
	draw_texture_rect(POINTER, Rect2(Vector2.ONE * -width * 0.5, Vector2.ONE * width), false)
	draw_set_transform(Vector2.ZERO)


func _pin(texture: Texture2D, point: Vector2) -> void:
	var side: float = size.x * (0.09 if _pins.is_empty() else 0.097)
	draw_texture_rect(texture, Rect2(project(point) - Vector2.ONE * side * 0.5, Vector2.ONE * side), false)
