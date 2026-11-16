class_name LevelMarker extends Button

signal level_selected(id: String)

const CROWN: Texture2D = preload("res://assets/battle/icons/rough/crown.png")
const LOCK: Texture2D = preload("res://assets/battle/icons/rough/lock.png")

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
		draw_circle(center, radius + 9, Color.WHITE)
	draw_circle(center + Vector2(0, 4), radius + 3, Color(0.15, 0.23, 0.2, 0.15))
	draw_circle(center, radius + 3, ink)
	draw_circle(center, radius, Color.WHITE)
	if level.is_boss:
		draw_texture_rect(CROWN, Rect2(center - Vector2(26, 26), Vector2(52, 52)), false)
		if not _unlocked:
			# Keep the boss identifiable even while its level is locked.
			draw_texture_rect(LOCK, Rect2(center + Vector2(16, -42), Vector2(28, 28)), false)
	elif not _unlocked:
		draw_texture_rect(LOCK, Rect2(center - Vector2(24, 24), Vector2(48, 48)), false)
	else:
		draw_circle(center, 10, ink)
