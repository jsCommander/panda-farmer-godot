@tool
class_name MapRoute extends Node2D

# --- Constants ---

const DOT_RADIUS: float = 7.5
const DOT_INNER_RADIUS: float = 4.5
const DOT_SPACING: float = 22.0
const MARKER_GAP: float = 4.0

# --- @onready ---

@onready var SB: GameSignalBus = null if Engine.is_editor_hint() else Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var PD: GamePlayerState = null if Engine.is_editor_hint() else Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState

# --- State ---
var _points: Array[MapPointData] = []


# --- Lifecycle ---

func _ready() -> void:
	if not Engine.is_editor_hint():
		SB.player_changed.connect(queue_redraw)
	queue_redraw()


func _draw() -> void:
	for index: int in range(_points.size() - 1):
		var first: MapPointData = _points[index]
		var next: MapPointData = _points[index + 1]
		if not Engine.is_editor_hint():
			var zone: ZoneData = PD.campaign.zone_for_level(next.level.id)
			if not PD.campaign.is_zone_available(zone) or PD.campaign.pending_zone_reveal_ids.has(zone.id):
				continue
		var unlocked: bool = Engine.is_editor_hint() or PD.campaign.is_level_unlocked(next.level.id)
		# Stop outside both illustrated rims; no dots show through their padding.
		var start_clearance: float = LevelMarker.artwork_radius(first.level) + DOT_RADIUS + MARKER_GAP
		var end_clearance: float = LevelMarker.artwork_radius(next.level) + DOT_RADIUS + MARKER_GAP
		var ink: Color = Color("b99b53") if unlocked else Color("aeb7af")
		var path: PackedVector2Array = path_between(index)
		for segment: int in range(path.size() - 1):
			_draw_segment(path[segment], path[segment + 1],
				start_clearance if segment == 0 else 0.0,
				end_clearance if segment == path.size() - 2 else 0.0, ink)

# --- Public ---

func configure(points: Array[MapPointData]) -> void:
	_points = points
	queue_redraw()


func path_between(index: int) -> PackedVector2Array:
	var path: PackedVector2Array = [_points[index].position]
	path.append_array(_points[index].route_to_next)
	path.append(_points[index + 1].position)
	return path

# --- Private ---

func _draw_segment(start: Vector2, end: Vector2, start_clearance: float, end_clearance: float, ink: Color) -> void:
	var visible_length: float = start.distance_to(end) - start_clearance - end_clearance
	if visible_length <= 0.0:
		return
	var direction: Vector2 = start.direction_to(end)
	var dot_count: int = floori(visible_length / DOT_SPACING) + 1
	var spacing: float = visible_length / maxi(1, dot_count - 1)
	for dot: int in dot_count:
		var along: float = visible_length * 0.5 if dot_count == 1 else dot * spacing
		var point: Vector2 = start + direction * (start_clearance + along)
		draw_circle(point, DOT_RADIUS, Color.WHITE, true, -1.0, true)
		draw_circle(point, DOT_INNER_RADIUS, ink, true, -1.0, true)
