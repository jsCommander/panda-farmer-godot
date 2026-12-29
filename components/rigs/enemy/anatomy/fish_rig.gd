@tool
class_name FishRig extends BaseEnemyRig

# --- Exports ---

@export var preview_parts: FishParts:
	set(value):
		preview_parts = value
		if Engine.is_editor_hint() and is_node_ready() and value != null:
			configure(value, 1.0)

# --- @onready ---

@onready var jaw_art: EnemySlot = %JawArt
@onready var tail_art: EnemySlot = %TailArt
@onready var lure_art: EnemySlot = %LureArt

# --- Private ---

func _sample() -> BaseEnemyParts:
	return preview_parts


func _apply_parts(parts: BaseEnemyParts) -> void:
	var skin: FishParts = parts as FishParts
	assert(skin != null, "Assign FishParts to this rig")
	jaw_art.assign(skin.jaw)
	tail_art.assign(skin.tail)
	lure_art.assign(skin.lure)
