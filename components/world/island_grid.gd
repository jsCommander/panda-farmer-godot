class_name IslandGrid extends RefCounted

# --- Constants ---

const AREA: Rect2i = Rect2i(-32, -40, 65, 54)
const HARBOR: Vector2i = Vector2i(0, 12)
const MARKET: Vector2i = Vector2i(-3, 3)
const SMITHY: Vector2i = Vector2i(3, 3)
const GATE_ROW: int = -28

# --- State ---

var paths: Dictionary[Vector2i, bool] = {}
var trails: Dictionary[Vector2i, bool] = {}
var land: Dictionary[Vector2i, bool] = {}
var homes: Array[Vector2] = []
var gate: Vector2
var locked: bool = false
var _navigation: AStarGrid2D = AStarGrid2D.new()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

# --- Public ---

func generate(zone: ZoneData, lock_summit: bool = false) -> void:
	locked = lock_summit
	_rng.seed = zone.id.hash()
	# Два берега лагуны сходятся у перевала. За ним одна тропа к боссу.
	var village: Vector2 = Vector2(0, 6)
	var west: Vector2 = Vector2(-8, 6)
	var grove: Vector2 = _point(-17, -4)
	var cape: Vector2 = _point(-13, -17)
	var east: Vector2 = _point(12, 3)
	var cliffs: Vector2 = _point(18, -10)
	var fork: Vector2 = _point(7, -18)
	var pass_top: Vector2 = _point(-2, -23)
	var summit: Vector2 = Vector2(_rng.randi_range(-9, 9), -33)
	for chain: Array in [[village, west, grove, cape, pass_top, summit],
			[village, east, cliffs, fork, pass_top], [village, Vector2(0, -3), grove]]:
		for i: int in range(1, chain.size()):
			_trail(chain[i - 1], chain[i])
	var camps: Array[Vector2] = [west, grove, east, cape, cliffs, fork]
	if zone.id == "forest":
		camps[0] = Vector2(-19, 5)
		camps[2] = Vector2(21, 1)
		_trail(west, camps[0])
		_trail(east, camps[2])
	if zone.levels.size() > camps.size() + 1:
		var cove: Vector2 = _point(-25, -12)
		var ridge: Vector2 = _point(19, -23)
		_trail(grove, cove)
		_trail(cove, cape)
		_trail(cliffs, ridge)
		_trail(ridge, fork)
		camps.append_array([cove, ridge])
	for i: int in zone.levels.size():
		var point: Vector2 = summit if i == zone.levels.size() - 1 else camps[i]
		homes.append(point)
		_patch(point, 4.3 if point == summit else 3.4)
	_patch(village, 6.7)
	for house: Vector2i in [MARKET, SMITHY]:
		for x: int in range(-2, 3):
			for y: int in range(-3, 1):
				var cell: Vector2i = house + Vector2i(x + signi(house.x), y)
				paths.erase(cell)
				trails.erase(cell)
				land[cell] = true
	for y: int in range(6, 13):
		var pier: Vector2i = Vector2i(0, y)
		paths[pier] = true
		if y <= 8:
			trails[pier] = true
	_navigation.region = AREA
	_navigation.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_navigation.update()
	_navigation.fill_solid_region(AREA, true)
	for cell: Vector2i in paths:
		if not locked or cell.y > GATE_ROW:
			_navigation.set_point_solid(cell, false)


func can_walk(point: Vector2) -> bool:
	return (not locked or roundi(point.y) > GATE_ROW) and paths.has(Vector2i(point.round()))


func route(start: Vector2, finish: Vector2) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if not can_walk(finish):
		return result
	var cells: Array[Vector2i] = _navigation.get_id_path(Vector2i(start.round()), Vector2i(finish.round()))
	if cells.is_empty():
		return result
	for i: int in range(1, cells.size() - 1):
		if cells[i] - cells[i - 1] != cells[i + 1] - cells[i]:
			result.append(Vector2(cells[i]))
	result.append(finish)
	return result

# --- Private ---

func _point(x: int, y: int) -> Vector2:
	return Vector2(x + _rng.randi_range(-2, 2), y + _rng.randi_range(-2, 2))


func _trail(a: Vector2, b: Vector2) -> void:
	var bend: Vector2 = a.lerp(b, 0.5) + a.direction_to(b).orthogonal() * _rng.randf_range(-6, 6)
	var steps: int = ceili((a.distance_to(bend) + bend.distance_to(b)) * 2)
	for i: int in steps + 1:
		var t: float = float(i) / steps
		var p: Vector2 = a.lerp(bend, t).lerp(bend.lerp(b, t), t)
		var cell: Vector2i = Vector2i(p.round())
		if b.y == -33 and cell.y == GATE_ROW:
			gate = Vector2(cell)
		if cell.y <= 8:
			trails[cell] = true
		_patch(p, 1.65 + 0.6 * sin(t * PI))


func _patch(center: Vector2, radius: float) -> void:
	var extent: int = ceili(radius + 2.0)
	for x: int in range(-extent, extent + 1):
		for y: int in range(-extent, extent + 1):
			var cell: Vector2i = Vector2i(center.round()) + Vector2i(x, y)
			if not AREA.has_point(cell) or cell.y > 9:
				continue
			var distance: float = center.distance_to(cell)
			if distance <= radius + 1.65:
				land[cell] = true
			if distance <= radius and cell.y <= 8:
				paths[cell] = true
