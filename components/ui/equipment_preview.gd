class_name EquipmentPreview extends Control

const CONCEALED: ShaderMaterial = preload("res://resources/concealed_art.tres")

@onready var rig: PandaRig = $PandaRig


func _ready() -> void:
	resized.connect(_layout)
	_layout()


func configure(items: Dictionary[int, String], concealed_slot: int = -1) -> void:
	rig.apply_items(items)
	rig.head_item.self_modulate = Color.BLACK if concealed_slot == Constants.CosmeticSlot.HEAD else Color.WHITE
	rig.hand_item.self_modulate = Color.BLACK if concealed_slot == Constants.CosmeticSlot.HAND else Color.WHITE
	rig.head_item.material = CONCEALED if concealed_slot == Constants.CosmeticSlot.HEAD else null
	rig.hand_item.material = CONCEALED if concealed_slot == Constants.CosmeticSlot.HAND else null


func _layout() -> void:
	rig.position = size * Vector2(0.5, 0.52)
	rig.scale = Vector2.ONE * minf(size.x / 600.0, size.y / 650.0)
