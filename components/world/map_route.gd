@tool
class_name MapRoute extends Node2D

# --- Constants ---

const DOT_RADIUS: float = 7.5
const DOT_INNER_RADIUS: float = 4.5
const DOT_SPACING: float = 22.0
const MARKER_GAP: float = 4.0

# --- State ---
var _points: Array[MapPointData] = []


# --- Lifecycle ---

func _ready() -> void:
	if not Engine.is_editor_hint():
		SB.profile_changed.connect(queue_redraw)
	queue_redraw()


func _draw() -> void:
	for index: int in range(_points.size() - 1):
		var first: MapPointData = _points[index]
		var next: MapPointData = _points[index + 1]
		if not Engine.is_editor_hint():
			var zone: ZoneData = DR.zone_for_level(next.level.id)
			if not PD.profile.is_zone_unlocked(DR.campaign.zones.find(zone), DR.campaign):
				continue
		var start: Vector2 = first.position
		var end: Vector2 = next.position
		var unlocked: bool = Engine.is_editor_hint() or PD.profile.is_level_unlocked(next.level.id, DR.campaign)
		# Stop outside both illustrated rims; no dots show through their padding.
		var start_clearance: float = LevelMarker.artwork_radius(first.level) + DOT_RADIUS + MARKER_GAP
		var end_clearance: float = LevelMarker.artwork_radius(next.level) + DOT_RADIUS + MARKER_GAP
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

func configure(points: Array[MapPointData]) -> void:
	_points = points
	queue_redraw()
