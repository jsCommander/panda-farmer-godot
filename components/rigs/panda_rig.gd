@tool
class_name PandaRig extends Node2D

# --- Constants ---

const CONCEALED: ShaderMaterial = preload("res://resources/concealed_art.tres")

# --- Exports ---

@export var follow_profile: bool = true

# --- @onready ---

@onready var head_item: Sprite2D = %HeadItem
@onready var hand_item: Sprite2D = %HandItem
@onready var left_ear: Sprite2D = %LeftEar
@onready var right_ear: Sprite2D = %RightEar
@onready var left_leg: Sprite2D = %LeftLeg
@onready var right_leg: Sprite2D = %RightLeg

# --- Lifecycle ---

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	if follow_profile:
		SB.player_changed.connect(_on_player_changed)
		_on_player_changed()

# --- Handlers ---

func _on_player_changed() -> void:
	apply_items(PD.player.equipped_items())

# --- Public ---

func standing_point() -> Vector2:
	var feet: Rect2 = (left_leg.transform * left_leg.get_rect()).merge(
		right_leg.transform * right_leg.get_rect())
	return Vector2(feet.get_center().x, feet.end.y)


func apply_items(items: Dictionary[int, String]) -> void:
	head_item.texture = null
	hand_item.texture = null
	left_ear.show()
	right_ear.show()
	for slot: int in items:
		var item: ItemData = DR.items.get(items[slot])
		if item == null:
			continue
		var sprite: Sprite2D = head_item if slot == Constants.EquipmentSlotKind.HEAD else hand_item
		sprite.texture = item.texture
		sprite.offset = item.offset
		sprite.scale = item.item_scale
		sprite.rotation_degrees = item.rotation_degrees
		if slot == Constants.EquipmentSlotKind.HEAD:
			left_ear.visible = not item.hide_ears
			right_ear.visible = not item.hide_ears


func set_concealed_slot(slot: int = -1) -> void:
	head_item.self_modulate = Color.BLACK if slot == Constants.EquipmentSlotKind.HEAD else Color.WHITE
	hand_item.self_modulate = Color.BLACK if slot == Constants.EquipmentSlotKind.HAND else Color.WHITE
	head_item.material = CONCEALED if slot == Constants.EquipmentSlotKind.HEAD else null
	hand_item.material = CONCEALED if slot == Constants.EquipmentSlotKind.HAND else null
