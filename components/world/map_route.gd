@tool
extends Node2D

const DOT_RADIUS: float = 7.5
const DOT_INNER_RADIUS: float = 4.5
const DOT_SPACING: float = 22.0
const MARKER_GAP: float = 4.0

@export var campaign: CampaignData
var _markers: Array[LevelMarker] = []
var _links: Array[Vector2i] = []


func _ready() -> void:
	var island: MapIsland = get_parent() as MapIsland
	if island != null:
		# The island owns its internal route, including its standalone editor preview.
		_markers = island.ordered_markers()
		for index: int in range(_markers.size() - 1):
			_links.append(Vector2i(index, index + 1))
	elif campaign != null:
		# The world scene only connects each island's exit to the next one's entry.
		var islands: Dictionary[String, MapIsland] = {}
		for child: Node in get_parent().get_children():
			if child is MapIsland and child.zone != null:
				islands[child.zone.id] = child
				child.item_rect_changed.connect(queue_redraw)
				child.layout_changed.connect(queue_redraw)
		for index: int in range(campaign.zones.size() - 1):
			var from_id: String = campaign.zones[index].id
			var to_id: String = campaign.zones[index + 1].id
			if not islands.has(from_id) or not islands.has(to_id):
				continue
			var from: Array[LevelMarker] = islands[from_id].ordered_markers()
			var to: Array[LevelMarker] = islands[to_id].ordered_markers()
			if from.is_empty() or to.is_empty():
				continue
			_markers.append(from.back())
			_markers.append(to.front())
			_links.append(Vector2i(_markers.size() - 2, _markers.size() - 1))
	for marker: LevelMarker in _markers:
		if not marker.item_rect_changed.is_connected(queue_redraw):
			marker.item_rect_changed.connect(queue_redraw)
	if not Engine.is_editor_hint():
		SB.profile_changed.connect(queue_redraw)
	queue_redraw()


func _draw() -> void:
	for link: Vector2i in _links:
		var first: LevelMarker = _markers[link.x]
		var next: LevelMarker = _markers[link.y]
		if not Engine.is_editor_hint():
			var zone: ZoneData = DR.zone_for_level(next.level.id)
			if not PD.profile.is_zone_unlocked(DR.campaign.zones.find(zone), DR.campaign):
				continue
		var start: Vector2 = first.center_in(self)
		var end: Vector2 = next.center_in(self)
		var unlocked: bool = Engine.is_editor_hint() or PD.profile.is_level_unlocked(next.level.id, DR.campaign)
		# Stop outside both illustrated rims; no dots show through their padding.
		var start_clearance: float = first.artwork_radius_in(self) + DOT_RADIUS + MARKER_GAP
		var end_clearance: float = next.artwork_radius_in(self) + DOT_RADIUS + MARKER_GAP
		var visible_length: float = start.distance_to(end) - start_clearance - end_clearance
		if visible_length <= 0.0:
			continue
		var direction: Vector2 = start.direction_to(end)
		var dot_count: int = floori(visible_length / DOT_SPACING) + 1
		var spacing: float = visible_length / maxi(1, dot_count - 1)
		var ink: Color = Color("b99b53") if unlocked else Color("aeb7af")
		for dot: int in dot_count:
			var along: float = visible_length * 0.5 if dot_count == 1 else dot * spacing
			var point: Vector2 = start + direction * (start_clearance + along)
			draw_circle(point, DOT_RADIUS, Color.WHITE, true, -1.0, true)
			draw_circle(point, DOT_INNER_RADIUS, ink, true, -1.0, true)
