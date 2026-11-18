@tool
class_name MapRoute extends Node2D

# --- Constants ---

const DOT_RADIUS: float = 7.5
const DOT_INNER_RADIUS: float = 4.5
const DOT_SPACING: float = 22.0
const MARKER_GAP: float = 4.0

# --- State ---
var _markers: Array[LevelMarker] = []
var _links: Array[Vector2i] = []


# --- Lifecycle ---

func _ready() -> void:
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

# --- Public ---

func configure(markers: Array[LevelMarker], links: Array[Vector2i]) -> void:
	for marker: LevelMarker in _markers:
		if is_instance_valid(marker) and marker.item_rect_changed.is_connected(queue_redraw):
			marker.item_rect_changed.disconnect(queue_redraw)
	_markers = markers.duplicate()
	_links = links.duplicate()
	for marker: LevelMarker in _markers:
		if not marker.item_rect_changed.is_connected(queue_redraw):
			marker.item_rect_changed.connect(queue_redraw)
	queue_redraw()
