class_name LevelMarker extends Button

signal level_selected(id: String)

var level: CampaignLevelData
var color: Color = Color.WHITE
var _unlocked: bool = false
var _selected: bool = false


func _ready() -> void:
	pressed.connect(func() -> void: level_selected.emit(level.id))
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func configure(data: CampaignLevelData, zone_color: Color) -> void:
	level = data
	color = zone_color
	position = level.map_position - size * 0.5
	refresh()


func refresh() -> void:
	_unlocked = PD.profile.is_level_unlocked(level.id, DR.campaign)
	queue_redraw()


func set_selected(value: bool) -> void:
	_selected = value
	queue_redraw()


func _has_point(point: Vector2) -> bool:
	# Circular targets avoid stealing taps in the corners of neighbouring buttons.
	var radius: float = minf(size.x, size.y) * 0.5
	return point.distance_squared_to(size * 0.5) <= radius * radius


func _draw() -> void:
	if level == null:
		return
	var center: Vector2 = size * 0.5
	var radius: float = 44.0 if level.is_boss else 38.0
	var ink: Color = color.darkened(0.3) if _unlocked else Color("8c9994")
	if _selected or is_hovered() or has_focus():
		draw_circle(center, radius + 9, Color(1, 0.99, 0.91, 0.8))
	draw_circle(center + Vector2(0, 4), radius + 3, Color(0.15, 0.23, 0.2, 0.15))
	draw_circle(center, radius + 3, ink)
	draw_circle(center, radius, Color("fff9e8") if _unlocked else Color("d6ddd1"))
	if level.is_boss:
		var crown: PackedVector2Array = PackedVector2Array([
			center + Vector2(-17, -10), center + Vector2(-9, -2), center + Vector2(0, -15),
			center + Vector2(9, -2), center + Vector2(17, -10), center + Vector2(12, 13), center + Vector2(-12, 13)])
		draw_colored_polygon(crown, ink)
	else:
		draw_circle(center, 10, ink)
