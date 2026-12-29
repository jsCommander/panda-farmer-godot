@tool
class_name CrawlerRig extends BaseEnemyRig

# --- Exports ---

@export var preview_parts: CrawlerParts:
	set(value):
		preview_parts = value
		if Engine.is_editor_hint() and is_node_ready() and value != null:
			configure(value, 1.0)

# --- @onready ---

@onready var left_claw_art: EnemySlot = %LeftClawArt
@onready var right_claw_art: EnemySlot = %RightClawArt
@onready var crest_art: EnemySlot = %CrestArt
@onready var front_left_art: EnemySlot = %FrontLeftArt
@onready var front_right_art: EnemySlot = %FrontRightArt
@onready var rear_left_art: EnemySlot = %RearLeftArt
@onready var rear_right_art: EnemySlot = %RearRightArt
@onready var hind_leg_art: EnemySlot = %HindLegArt

# --- Private ---

func _sample() -> BaseEnemyParts:
	return preview_parts


func _apply_parts(parts: BaseEnemyParts) -> void:
	var skin: CrawlerParts = parts as CrawlerParts
	assert(skin != null, "Assign CrawlerParts to this rig")
	left_claw_art.assign(skin.left_claw)
	right_claw_art.assign(skin.right_claw)
	crest_art.assign(skin.crest)
	front_left_art.assign(skin.front_left)
	front_right_art.assign(skin.front_right)
	rear_left_art.assign(skin.rear_left)
	rear_right_art.assign(skin.rear_right)
	hind_leg_art.assign(skin.hind_leg)
