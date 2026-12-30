@tool
class_name MapCanvas extends TextureRect

# --- Constants ---

const PORTS: Array[Vector2] = [
	Vector2(180, 118), Vector2(505, 202), Vector2(880, 105), Vector2(1200, 185),
	Vector2(1055, 394), Vector2(705, 335), Vector2(390, 467), Vector2(128, 362),
	Vector2(182, 638), Vector2(530, 701), Vector2(853, 561), Vector2(1214, 618),
	Vector2(1088, 878), Vector2(752, 825), Vector2(417, 888), Vector2(132, 856),
]
const CELL: int = 12

# --- Signals ---

signal level_selected(id: String)

# --- Exports ---

@export var campaign: CampaignData

# --- @onready ---

@onready var PD: GamePlayerState = null if Engine.is_editor_hint() else Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var connections: MapRoute = %Connections

# --- State ---

var points: Array[MapPointData] = []
var _islands: Array[MapIsland] = []
var _islands_by_id: Dictionary[String, MapIsland] = {}
var _water: AStarGrid2D = AStarGrid2D.new()

# --- Lifecycle ---

func _ready() -> void:
	if campaign == null and Engine.is_editor_hint():
		return
	assert(campaign != null, "MapCanvas %s: assign a CampaignData resource." % get_path())
	var generated: Array[MapIsland] = []
	for child: Node in get_children():
		if child is not MapIsland:
			continue
		var island: MapIsland = child
		var id: String = island.generated_zone_id
		if id.is_empty() and island.zone != null:
			id = island.zone.id
		if Engine.is_editor_hint() and id.is_empty():
			return
		assert(not id.is_empty() and not _islands_by_id.has(id), "Map islands need unique zone IDs: " + id)
		_islands_by_id[id] = island
		if not island.generated_zone_id.is_empty():
			generated.append(island)
	for zone: ZoneData in campaign.zones:
		if Engine.is_editor_hint() and not _islands_by_id.has(zone.id):
			return
		_islands.append(_islands_by_id[zone.id])
	_islands.append_array(generated)
	if not Engine.is_editor_hint():
		_water.region = Rect2i(9, 7, 96, 78)
		_water.cell_size = Vector2.ONE * CELL
		_water.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		_water.jumping_enabled = true
		_water.update()
		for i: int in _islands.size():
			var island: MapIsland = _islands[i]
			island.scale = Vector2.ONE * minf(207.0 / island.size.x, 152.0 / island.size.y)
			island.position = PORTS[i] - island.size * island.scale * 0.5
			for y: int in range(_water.region.position.y, _water.region.end.y):
				for x: int in range(_water.region.position.x, _water.region.end.x):
					if ((Vector2(x, y) * CELL - PORTS[i]) / Vector2(136, 88)).length() < 1.0:
						_water.set_point_solid(Vector2i(x, y))
	for island: MapIsland in _islands:
		island.level_selected.connect(level_selected.emit)
		if Engine.is_editor_hint():
			island.item_rect_changed.connect(_on_layout_changed)
			island.layout_changed.connect(_on_layout_changed)
	_on_layout_changed()

func _draw() -> void:
	if Engine.is_editor_hint():
		return
	for island: MapIsland in _islands:
		var bounds: Rect2 = island.get_global_rect()
		var tint: Color = Color("c2f5df") if PD.campaign.is_zone_available(island.zone) else Color("98dfda")
		draw_set_transform(bounds.get_center(), 0.0, Vector2(1.0, 0.62))
		draw_circle(Vector2.ZERO, 121.0, tint, true, -1, true)
		draw_arc(Vector2.ZERO, 131.0, 0.22, 2.74, 40, Color("edffed"), 3.0, true)
		draw_arc(Vector2.ZERO, 128.0, 3.6, 5.65, 36, Color("edffed"), 2.0, true)
	draw_set_transform(Vector2.ZERO)

# --- Handlers ---

func _on_layout_changed() -> void:
	points.clear()
	for island: MapIsland in _islands:
		points.append_array(island.points_in(self))
	connections.configure(points)

# --- Public ---

func island_for_zone(id: String) -> MapIsland:
	return _islands_by_id[id]


func harbor(island: MapIsland) -> Vector2:
	return ((island.get_global_rect().get_center() + Vector2(0, 108)) / CELL).round() * CELL


func course(start: MapIsland, finish: MapIsland) -> PackedVector2Array:
	var path: PackedVector2Array = _water.get_point_path(Vector2i(harbor(start) / CELL), Vector2i(harbor(finish) / CELL))
	assert(path.size() > 1, "Keep all harbors connected by open water on the chart.")
	return path


func level_at(point: Vector2) -> CampaignLevelData:
	for island: MapIsland in _islands:
		var level: CampaignLevelData = island.level_at(point)
		if level != null:
			return level
	return null


func island_at(point: Vector2) -> MapIsland:
	for island: MapIsland in _islands:
		if island.get_global_rect().has_point(point):
			return island
	return null


func zone_at(point: Vector2) -> ZoneData:
	var island: MapIsland = island_at(point)
	return island.zone if island != null else null


func set_selected(level: CampaignLevelData) -> void:
	for island: MapIsland in _islands:
		island.set_selected(level)


func refresh() -> bool:
	queue_redraw()
	var changed: bool = false
	for island: MapIsland in _islands:
		if not island.generated_zone_id.is_empty():
			var zone: ZoneData = PD.campaign.zone_by_id(island.generated_zone_id)
			if island.zone != zone:
				island.bind_zone(zone)
				changed = true
				continue
		island.refresh()
	if changed:
		_on_layout_changed()
	return changed
