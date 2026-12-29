@tool
class_name TentaclesRig extends BaseEnemyRig

# --- Exports ---

@export var preview_parts: TentaclesParts:
	set(value):
		preview_parts = value
		if Engine.is_editor_hint() and is_node_ready() and value != null:
			configure(value, 1.0)

# --- @onready ---

@onready var left_tentacle_art: EnemySlot = %LeftTentacleArt
@onready var right_tentacle_art: EnemySlot = %RightTentacleArt
@onready var crown_art: EnemySlot = %CrownArt
@onready var outer_left_art: EnemySlot = %OuterLeftArt
@onready var outer_right_art: EnemySlot = %OuterRightArt

# --- Private ---

func _sample() -> BaseEnemyParts:
	return preview_parts


func _apply_parts(parts: BaseEnemyParts) -> void:
	var skin: TentaclesParts = parts as TentaclesParts
	assert(skin != null, "Assign TentaclesParts to this rig")
	left_tentacle_art.assign(skin.left_tentacle)
	right_tentacle_art.assign(skin.right_tentacle)
	crown_art.assign(skin.crown)
	outer_left_art.assign(skin.outer_left)
	outer_right_art.assign(skin.outer_right)
