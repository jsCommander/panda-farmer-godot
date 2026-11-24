@tool
class_name MapIsland extends TextureRect

# --- Constants ---

const MARKER: PackedScene = preload("res://components/ui/map/ui_level_marker.tscn")

# --- Signals ---

signal layout_changed
signal level_selected(id: String)

# --- Exports ---

@export var zone: ZoneData
@export var points: Array[MapPointData] = []:
	set(value):
		for point: MapPointData in points:
			if point != null and point.changed.is_connected(_on_points_changed):
				point.changed.disconnect(_on_points_changed)
		points = value
		for point: MapPointData in points:
			if point != null and not point.changed.is_connected(_on_points_changed):
				point.changed.connect(_on_points_changed)
		_on_points_changed()

# --- @onready ---

@onready var zone_name: Backplate = %ZoneName
@onready var zone_label: Label = %Name

# --- State ---

var _markers: Array[LevelMarker] = []

# --- Lifecycle ---

func _ready() -> void:
	set_notify_transform(true)
	_on_points_changed()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		layout_changed.emit()


func _get_configuration_warnings() -> PackedStringArray:
	return validate_points()

# --- Handlers ---

func _on_points_changed() -> void:
	if not is_instance_valid(zone_label):
		return
	if not Engine.is_editor_hint():
		var errors: PackedStringArray = validate_points()
		assert(errors.is_empty(), "Map island %s: %s" % [get_path(), "; ".join(errors)])
	for marker: LevelMarker in _markers:
		marker.free()
	_markers.clear()
	for point: MapPointData in points:
		if point == null or point.level == null:
			continue
		var marker: LevelMarker = MARKER.instantiate()
		marker.level = point.level
		marker.color = zone.color if zone != null else Color.WHITE
		marker.position = point.position - marker.size * 0.5
		marker.level_selected.connect(level_selected.emit)
		add_child(marker)
		_markers.append(marker)
	if not Engine.is_editor_hint():
		refresh()
	update_configuration_warnings()
	layout_changed.emit()

# --- Public ---

func validate_points() -> PackedStringArray:
	if zone == null:
		return ["Assign this island's ZoneData resource."]
	if points.size() != zone.levels.size():
		return ["Place one point for every level in this island's zone."]
	for index: int in points.size():
		if points[index] == null or points[index].level != zone.levels[index]:
			return ["Island points must reference their zone's levels in campaign order."]
		if index > 0 and points[index].position.x <= points[index - 1].position.x:
			return ["Map island %s: level %s must be to the right of %s; place lessons left to right, with the boss last." % [
				zone.id, points[index].level.id, points[index - 1].level.id]]
	return []


func points_in(canvas: CanvasItem) -> Array[MapPointData]:
	var result: Array[MapPointData] = []
	var transform_to_map: Transform2D = canvas.get_global_transform().affine_inverse() * get_global_transform()
	for point: MapPointData in points:
		var map_point: MapPointData = MapPointData.new()
		map_point.position = transform_to_map * point.position
		map_point.level = point.level
		for bend: Vector2 in point.route_to_next:
			map_point.route_to_next.append(transform_to_map * bend)
		result.append(map_point)
	return result


func level_at(point: Vector2) -> CampaignLevelData:
	for marker: LevelMarker in _markers:
		if marker.contains_world_point(point):
			return marker.level
	return null


func set_selected(level: CampaignLevelData) -> void:
	for marker: LevelMarker in _markers:
		marker.set_selected(marker.level == level)


func refresh() -> void:
	var unlocked: bool = PD.campaign.is_zone_unlocked(PD.campaign.zones.find(zone))
	# Only the alpha silhouette remains: no art details or enemy/level spoilers.
	self_modulate = Color.WHITE if unlocked else Color.BLACK
	for marker: LevelMarker in _markers:
		marker.visible = unlocked
		marker.refresh()
	zone_label.text = zone.display_name if unlocked else Constants.HIDDEN_MAP_TITLE
	zone_name.reset_size()
