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
var _islands_by_id: Dictionary[String, MapIsland] = {}

# --- Lifecycle ---

func _ready() -> void:
	if campaign == null and Engine.is_editor_hint():
		return
	assert(campaign != null, "MapCanvas %s: assign a CampaignData resource." % get_path())
	var islands: Dictionary[String, MapIsland] = {}
	for child: Node in get_children():
		if child is not MapIsland:
			continue
		var island: MapIsland = child
		if Engine.is_editor_hint() and (not campaign.zones.has(island.zone) or islands.has(island.zone.id)):
			return
		assert(campaign.zones.has(island.zone), "Map island %s: zone must belong to campaign %s." % [island.get_path(), campaign.id])
		assert(not islands.has(island.zone.id), "Duplicate map island: %s" % island.zone.id)
		islands[island.zone.id] = island
	for zone: ZoneData in campaign.zones:
		if Engine.is_editor_hint() and not islands.has(zone.id):
			return
		assert(islands.has(zone.id), "Missing map island: %s" % zone.id)
		var island: MapIsland = islands[zone.id]
		_islands.append(island)
		_islands_by_id[zone.id] = island
		island.level_selected.connect(level_selected.emit)
		if Engine.is_editor_hint():
			island.item_rect_changed.connect(_on_layout_changed)
			island.layout_changed.connect(_on_layout_changed)
	_on_layout_changed()

# --- Handlers ---

func _on_layout_changed() -> void:
	points.clear()
	for island: MapIsland in _islands:
		if Engine.is_editor_hint() and not island.validate_points().is_empty():
			connections.configure(points)
			return
		points.append_array(island.points_in(self))
	connections.configure(points)

# --- Public ---

func island_for_zone(id: String) -> MapIsland:
	return _islands_by_id[id]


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
