class_name EquipmentPreview extends Control

# --- Constants ---

const FIT_MARGIN: float = 2.0

# --- @onready ---

@onready var rig: PandaRig = %PandaRig


# --- Lifecycle ---

func _ready() -> void:
	resized.connect(_on_resized)
	_layout()


# --- Handlers ---

func _on_resized() -> void:
	_layout()

# --- Public ---

func configure(items: Dictionary[int, String], concealed_slot: int = -1) -> void:
	rig.apply_items(items)
	rig.set_concealed_slot(concealed_slot)


# --- Private ---

func _layout() -> void:
	rig.position = size * Vector2(0.5, 0.52)
	var available: Vector2 = (size - Vector2.ONE * FIT_MARGIN * 2.0).max(Vector2.ZERO)
	rig.scale = Vector2.ONE * minf(available.x / 600.0, available.y / 650.0)
