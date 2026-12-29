@tool
class_name CoreRig extends BaseEnemyRig

# --- Exports ---

@export var preview_parts: CoreParts:
	set(value):
		preview_parts = value
		if Engine.is_editor_hint() and is_node_ready() and value != null:
			configure(value, 1.0)

# --- @onready ---

@onready var left_side_art: EnemySlot = %LeftSideArt
@onready var right_side_art: EnemySlot = %RightSideArt
@onready var cap_art: EnemySlot = %CapArt

# --- Private ---

func _sample() -> BaseEnemyParts:
	return preview_parts


func _apply_parts(parts: BaseEnemyParts) -> void:
	var skin: CoreParts = parts as CoreParts
	assert(skin != null, "Assign CoreParts to this rig")
	left_side_art.assign(skin.left_side)
	right_side_art.assign(skin.right_side)
	cap_art.assign(skin.cap)
