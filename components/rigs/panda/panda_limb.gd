@tool
extends Bone2D

# --- Exports ---

@export var joint: Bone2D
@export var tip: Bone2D
@export var upper_skin: Bone2D
@export var lower_skin: Bone2D
## Both segments stretch equally; the hand or foot keeps its original size.
@export var stretch: float = 1.0:
	set(value):
		stretch = value
		if is_node_ready():
			_apply_stretch()

# --- Lifecycle ---

func _ready() -> void:
	_apply_stretch()

# --- Private ---

func _apply_stretch() -> void:
	joint.position.x = joint.rest.origin.x * stretch
	tip.position.x = tip.rest.origin.x * stretch
	upper_skin.scale.x = stretch
	lower_skin.scale.x = stretch
