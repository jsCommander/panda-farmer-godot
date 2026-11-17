@tool
class_name LevelMarker extends Button

signal level_selected(id: String)

const LEVEL_MARKER: Texture2D = preload("res://assets/battle/world_map/markers/level.png")
const BOSS_MARKER: Texture2D = preload("res://assets/battle/world_map/markers/boss.png")
const LOCKED_LEVEL_MARKER: Texture2D = preload("res://assets/battle/world_map/markers/level_locked.png")
const LOCKED_BOSS_MARKER: Texture2D = preload("res://assets/battle/world_map/markers/boss_locked.png")
const LOCK: Texture2D = preload("res://assets/battle/icons/rough/lock.png")
const LEVEL_RADIUS: float = 42.0
const BOSS_RADIUS: float = 52.5
# Generated circles occupy 224 px of their transparent 256 px canvases.
const SPRITE_FILL: float = 224.0 / 256.0

@export var level: CampaignLevelData:
	set(value):
		level = value
		queue_redraw()
@export var color: Color = Color.WHITE
var _unlocked: bool = false
var _selected: bool = false

@onready var rating: StarRating = %Rating
@onready var star_panel: PanelContainer = %Stars


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	if level == null:
		push_error("Map marker needs a CampaignLevelData resource: %s" % name)
		return
	pressed.connect(func() -> void: level_selected.emit(level.id))
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	refresh()


func center_in(canvas: CanvasItem) -> Vector2:
	# Read the authored node transform, never a second position in campaign data.
	return canvas.get_global_transform().affine_inverse() * get_global_transform() * (size * 0.5)


func artwork_radius_in(canvas: CanvasItem) -> float:
	var relative: Transform2D = canvas.get_global_transform().affine_inverse() * get_global_transform()
	return artwork_radius(level) * maxf(relative.x.length(), relative.y.length())


func _get_configuration_warnings() -> PackedStringArray:
	return ["Assign this marker's CampaignLevelData resource."] if level == null else []


func refresh() -> void:
	_unlocked = PD.profile.is_level_unlocked(level.id, DR.campaign)
	rating.value = PD.profile.stars.get(level.id, 0)
	star_panel.visible = _unlocked
	queue_redraw()


func set_selected(value: bool) -> void:
	_selected = value
	queue_redraw()


func _has_point(point: Vector2) -> bool:
	# Circular targets avoid stealing taps in the corners of neighbouring buttons.
	var radius: float = minf(size.x, size.y) * 0.5
	return point.distance_squared_to(size * 0.5) <= radius * radius


static func artwork_radius(data: CampaignLevelData) -> float:
	return BOSS_RADIUS if data.is_boss else LEVEL_RADIUS


func _draw() -> void:
	if level == null:
		return
	var center: Vector2 = size * 0.5
	var radius: float = artwork_radius(level)
	if _selected or is_hovered() or has_focus():
		draw_circle(center, radius + 7.0, Color.WHITE, true, -1.0, true)
		var highlight: Color = color.darkened(0.3) if _unlocked else Color("737b78")
		draw_arc(center, radius + 5.0, 0.0, TAU, 64, highlight, 2.0, true)
	var artwork: Texture2D
	var unlocked: bool = Engine.is_editor_hint() or _unlocked
	if unlocked:
		artwork = BOSS_MARKER if level.is_boss else LEVEL_MARKER
	else:
		artwork = LOCKED_BOSS_MARKER if level.is_boss else LOCKED_LEVEL_MARKER
	var artwork_size: Vector2 = Vector2.ONE * radius * 2.0 / SPRITE_FILL
	draw_texture_rect(artwork, Rect2(center - artwork_size * 0.5, artwork_size), false)
	if not unlocked:
		# Locked bosses keep the larger silhouette and thicker rim, but no gold.
		var lock_size: Vector2 = Vector2.ONE * (44.0 if level.is_boss else 36.0)
		draw_texture_rect(LOCK, Rect2(center - lock_size * 0.5, lock_size), false)
