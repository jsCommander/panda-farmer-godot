@tool
class_name MapCanvas extends TextureRect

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
	for island: MapIsland in _islands:
		island.level_selected.connect(level_selected.emit)
		if Engine.is_editor_hint():
			island.item_rect_changed.connect(_on_layout_changed)
			island.layout_changed.connect(_on_layout_changed)
	_on_layout_changed()

# --- Handlers ---

func _on_layout_changed() -> void:
	points.clear()
	for island: MapIsland in _islands:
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
		if island.zone != null and island.get_global_rect().has_point(point):
			return island.zone
	return null


func set_selected(level: CampaignLevelData) -> void:
	for island: MapIsland in _islands:
		island.set_selected(level)


func refresh() -> bool:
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
