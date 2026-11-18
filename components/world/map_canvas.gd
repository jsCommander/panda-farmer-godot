@tool
class_name MapCanvas extends TextureRect

# --- Signals ---

signal level_selected(id: String)

# --- Exports ---

@export var campaign: CampaignData

# --- @onready ---

@onready var connections: MapRoute = %Connections

# --- State ---

var points: Array[MapPointData] = []
var _islands: Array[MapIsland] = []

# --- Lifecycle ---

func _ready() -> void:
	if campaign == null:
		return
	var islands: Dictionary[String, MapIsland] = {}
	for child: Node in get_children():
		if child is not MapIsland:
			continue
		var island: MapIsland = child
		if not island.validate_points().is_empty() or not campaign.zones.has(island.zone):
			Log.log_error(name, "Map island must contain its campaign zone's ordered points: %s" % island.name)
			return
		if islands.has(island.zone.id):
			Log.log_error(name, "Duplicate map island: %s" % island.zone.id)
			return
		islands[island.zone.id] = island
	for zone: ZoneData in campaign.zones:
		if not islands.has(zone.id):
			Log.log_error(name, "Missing map island: %s" % zone.id)
			return
		var island: MapIsland = islands[zone.id]
		_islands.append(island)
		island.level_selected.connect(level_selected.emit)
		if Engine.is_editor_hint():
			island.item_rect_changed.connect(_on_layout_changed)
			island.layout_changed.connect(_on_layout_changed)
	_on_layout_changed()

# --- Handlers ---

func _on_layout_changed() -> void:
	points.clear()
	for island: MapIsland in _islands:
		if not island.validate_points().is_empty():
			connections.configure(points)
			return
		points.append_array(island.points_in(self))
	connections.configure(points)

# --- Public ---

func level_at(point: Vector2) -> CampaignLevelData:
	for island: MapIsland in _islands:
		var level: CampaignLevelData = island.level_at(point)
		if level != null:
			return level
	return null


func zone_at(point: Vector2) -> ZoneData:
	for island: MapIsland in _islands:
		if island.get_global_rect().has_point(point):
			return island.zone
	return null


func set_selected(level: CampaignLevelData) -> void:
	for island: MapIsland in _islands:
		island.set_selected(level)


func refresh() -> void:
	for island: MapIsland in _islands:
		island.refresh()
