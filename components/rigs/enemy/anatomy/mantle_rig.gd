@tool
class_name MantleRig extends BaseEnemyRig

# --- Exports ---

@export var preview_parts: MantleParts:
	set(value):
		preview_parts = value
		if Engine.is_editor_hint() and is_node_ready() and value != null:
			configure(value, 1.0)

# --- @onready ---

@onready var hand_art: EnemySlot = %HandArt
@onready var scythe_art: EnemySlot = %ScytheArt
@onready var hood_art: EnemySlot = %HoodArt
@onready var cloak_art: EnemySlot = %CloakArt

# --- Private ---

func _sample() -> BaseEnemyParts:
	return preview_parts


func _apply_parts(parts: BaseEnemyParts) -> void:
	var skin: MantleParts = parts as MantleParts
	assert(skin != null, "Assign MantleParts to this rig")
	hand_art.assign(skin.hand)
	scythe_art.assign(skin.scythe)
	hood_art.assign(skin.hood)
	cloak_art.assign(skin.cloak)
