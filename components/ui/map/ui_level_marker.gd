@tool
class_name LevelMarker extends Button

# --- Constants ---

const STATE_ARTWORK: Dictionary[Constants.LevelState, Texture2D] = {
	Constants.LevelState.LOCKED: preload("res://assets/battle/world_map/markers/level_locked.png"),
	Constants.LevelState.UNLOCKED: preload("res://assets/battle/world_map/markers/level_locked.png"),
	Constants.LevelState.COMPLETED: preload("res://assets/battle/world_map/markers/level.png"),
	Constants.LevelState.GOLD: preload("res://assets/battle/world_map/markers/boss.png"),
}
const LOCK: Texture2D = preload("res://assets/battle/icons/rough/lock.png")
const LEVEL_RADIUS: float = 42.0
const BOSS_RADIUS: float = 60.0
# Generated circles occupy 224 px of their transparent 256 px canvases.
const SPRITE_FILL: float = 224.0 / 256.0

# --- Signals ---

signal level_selected(id: String)

# --- Exports ---

@export var level: CampaignLevelData:
	set(value):
		level = value
		queue_redraw()
@export var state: Constants.LevelState = Constants.LevelState.UNLOCKED:
	set(value):
		state = value
		queue_redraw()

# --- @onready ---

@onready var PD: GamePlayerState = null if Engine.is_editor_hint() else Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState

# --- State ---

var _selected: bool = false

# --- Lifecycle ---

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	assert(level != null, "Map marker %s: assign a CampaignLevelData resource." % get_path())
	pressed.connect(func() -> void: level_selected.emit(level.id))
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	refresh()


func _get_configuration_warnings() -> PackedStringArray:
	return ["Assign this marker's CampaignLevelData resource."] if level == null else []


func _has_point(point: Vector2) -> bool:
	# Circular targets avoid stealing taps in the corners of neighbouring buttons.
	var radius: float = minf(size.x, size.y) * 0.5
	return point.distance_squared_to(size * 0.5) <= radius * radius


func _draw() -> void:
	if level == null:
		return
	var center: Vector2 = size * 0.5
	var radius: float = artwork_radius(level)
	if _selected or is_hovered() or has_focus():
		draw_circle(center, radius + 7.0, Color.WHITE, true, -1.0, true)
		draw_arc(center, radius + 5.0, 0.0, TAU, 64, Color("737b78"), 2.0, true)
	var artwork: Texture2D = STATE_ARTWORK[state]
	var artwork_size: Vector2 = Vector2.ONE * radius * 2.0 / SPRITE_FILL
	draw_texture_rect(artwork, Rect2(center - artwork_size * 0.5, artwork_size), false)
	if state == Constants.LevelState.LOCKED:
		var lock_size: Vector2 = Vector2.ONE * (44.0 if level.is_boss else 36.0)
		draw_texture_rect(LOCK, Rect2(center - lock_size * 0.5, lock_size), false)

# --- Public ---

func contains_world_point(point: Vector2) -> bool:
	return is_visible_in_tree() and _has_point(get_global_transform().affine_inverse() * point)


func refresh() -> void:
	state = PD.campaign.level_state(level.id)
	accessibility_name = Constants.HIDDEN_MAP_TITLE if state == Constants.LevelState.LOCKED \
		else LearningText.level_title(level, PD.campaign.learning_topic(level))
	match state:
		Constants.LevelState.LOCKED:
			accessibility_description = "Закрыт"
		Constants.LevelState.UNLOCKED:
			accessibility_description = "Не пройден"
		Constants.LevelState.COMPLETED:
			accessibility_description = "Пройден"
		Constants.LevelState.GOLD:
			accessibility_description = "Пройден на золото"


func set_selected(value: bool) -> void:
	_selected = value
	queue_redraw()


static func artwork_radius(data: CampaignLevelData) -> float:
	return BOSS_RADIUS if data.is_boss else LEVEL_RADIUS
