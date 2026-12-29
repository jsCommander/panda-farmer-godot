@tool
class_name HumanoidRig extends BaseEnemyRig

# --- Exports ---

@export var preview_parts: HumanoidParts:
	set(value):
		preview_parts = value
		if Engine.is_editor_hint() and is_node_ready() and value != null:
			configure(value, 1.0)

# --- @onready ---

@onready var near_leg: Bone2D = %NearLeg
@onready var far_leg: Bone2D = %FarLeg
@onready var far_arm_art: EnemySlot = %FarArmArt
@onready var near_arm_art: EnemySlot = %NearArmArt
@onready var top_art: EnemySlot = %TopArt
@onready var far_leg_art: EnemySlot = %FarLegArt
@onready var near_leg_art: EnemySlot = %NearLegArt
@onready var secondary_left_art: EnemySlot = %SecondaryLeftArt
@onready var secondary_right_art: EnemySlot = %SecondaryRightArt
@onready var outer_left_art: EnemySlot = %OuterLeftArt
@onready var outer_right_art: EnemySlot = %OuterRightArt

# --- State ---

var gasp: float = 0.0:
	set(value):
		gasp = value
		mouth_art.visible = value <= 0.01
		body_art.queue_redraw()

# --- Lifecycle ---

func _ready() -> void:
	super()
	body_art.draw.connect(_on_draw_mouth)

# --- Handlers ---

func _on_draw_mouth() -> void:
	if gasp <= 0.01:
		return
	var lip: PackedVector2Array = _parts.mouth
	var center: Vector2 = (lip[0] + lip[2]) * 0.5
	center.y = maxf(center.y, _parts.near_eye.y + _parts.near_eye.z + 26.0)
	var width: float = clampf(lip[2].x - lip[0].x, 60.0, 104.0)
	var drop: float = 16.1 + gasp * 11.5
	var opening: PackedVector2Array = PackedVector2Array()
	# Both lips bend down at the corners, even at the widest part of a sob.
	for index: int in 49:
		var angle: float = TAU * index / 48.0
		var x: float = -cos(angle)
		var jaw: float = -sin(angle) * 18.4 * gasp
		var fold: float = 3.83 * exp(-x * x * 18.0)
		opening.append(center + Vector2(width * x * 0.5, drop * x * x + jaw + fold))
	body_art.draw_colored_polygon(opening, Color("542034"))
	if _parts.fang:
		var tooth: PackedVector2Array = PackedVector2Array([opening[14],
			opening[16] + Vector2.DOWN * 19.17 * gasp, opening[18]])
		body_art.draw_colored_polygon(tooth, Color.WHITE)
		body_art.draw_polyline(tooth, Color.BLACK, 3.83, true)
	body_art.draw_polyline(opening, Color.BLACK, 5.37, true)

# --- Public ---

func run_away() -> void:
	super()
	if not _parts.full_canvas:
		return
	near_leg.position.x = near_leg.rest.origin.x * 0.18
	far_leg.position.x = far_leg.rest.origin.x * 0.18
	body.position.y = body.rest.origin.y - 20.0
	eyes.cry()

# --- Private ---

func _sample() -> BaseEnemyParts:
	return preview_parts


func _apply_parts(parts: BaseEnemyParts) -> void:
	var skin: HumanoidParts = parts as HumanoidParts
	assert(skin != null, "Assign HumanoidParts to this rig")
	# The full-canvas artwork includes the hidden ends of the limbs.
	far_arm_art.show_behind_parent = skin.full_canvas
	far_leg_art.show_behind_parent = skin.full_canvas
	near_leg_art.show_behind_parent = skin.full_canvas
	far_arm_art.assign(skin.far_arm)
	near_arm_art.assign(skin.near_arm)
	top_art.assign(skin.top)
	far_leg_art.assign(skin.far_leg)
	near_leg_art.assign(skin.near_leg)
	secondary_left_art.assign(skin.secondary_left)
	secondary_right_art.assign(skin.secondary_right)
	outer_left_art.assign(skin.outer_left)
	outer_right_art.assign(skin.outer_right)
