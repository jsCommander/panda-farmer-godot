@tool
class_name MapCanvas extends TextureRect

# --- Exports ---

@export var campaign: CampaignData

# --- @onready ---

@onready var connections: MapRoute = %Connections

# --- Lifecycle ---

func _ready() -> void:
	if campaign == null:
		return
	var islands: Dictionary[String, MapIsland] = {}
	for child: Node in get_children():
		if child is MapIsland and child.zone != null:
			islands[child.zone.id] = child
			child.item_rect_changed.connect(connections.queue_redraw)
			child.layout_changed.connect(connections.queue_redraw)
	var markers: Array[LevelMarker] = []
	var links: Array[Vector2i] = []
	for index: int in range(campaign.zones.size() - 1):
		var from_id: String = campaign.zones[index].id
		var to_id: String = campaign.zones[index + 1].id
		if not islands.has(from_id) or not islands.has(to_id):
			continue
		var from: Array[LevelMarker] = islands[from_id].ordered_markers()
		var to: Array[LevelMarker] = islands[to_id].ordered_markers()
		if from.is_empty() or to.is_empty():
			continue
		markers.append(from.back())
		markers.append(to.front())
		links.append(Vector2i(markers.size() - 2, markers.size() - 1))
	connections.configure(markers, links)
