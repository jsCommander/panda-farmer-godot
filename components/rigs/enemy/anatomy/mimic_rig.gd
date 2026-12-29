@tool
class_name MimicRig extends BaseEnemyRig

# --- Exports ---

@export var preview_parts: MimicParts:
	set(value):
		preview_parts = value
		if Engine.is_editor_hint() and is_node_ready() and value != null:
			configure(value, 1.0)

# --- @onready ---

@onready var left_foot_art: EnemySlot = %LeftFootArt
@onready var right_foot_art: EnemySlot = %RightFootArt
@onready var lid_art: EnemySlot = %LidArt

# --- Private ---

func _sample() -> BaseEnemyParts:
	return preview_parts


func _apply_parts(parts: BaseEnemyParts) -> void:
	var skin: MimicParts = parts as MimicParts
	assert(skin != null, "Assign MimicParts to this rig")
	left_foot_art.assign(skin.left_foot)
	right_foot_art.assign(skin.right_foot)
	lid_art.assign(skin.lid)
