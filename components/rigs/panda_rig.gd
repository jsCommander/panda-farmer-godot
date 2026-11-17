class_name PandaRig extends Node2D

@export var follow_profile: bool = true

# --- @onready ---

@onready var head_item: Sprite2D = %HeadItem
@onready var hand_item: Sprite2D = %HandItem
@onready var left_ear: Sprite2D = %LeftEar
@onready var right_ear: Sprite2D = %RightEar

# --- Lifecycle ---

func _ready() -> void:
	if follow_profile:
		SB.profile_changed.connect(_on_profile_changed)
		_on_profile_changed()

# --- Handlers ---

func _on_profile_changed() -> void:
	apply_items(PD.profile.equipped_cosmetics)

# --- Public ---

func apply_items(items: Dictionary[int, String]) -> void:
	head_item.texture = null
	hand_item.texture = null
	left_ear.show()
	right_ear.show()
	for slot: int in items:
		var item: CosmeticData = DR.cosmetics.get(items[slot])
		if item == null:
			continue
		var sprite: Sprite2D = head_item if slot == Constants.CosmeticSlot.HEAD else hand_item
		sprite.texture = item.texture
		sprite.offset = item.offset
		sprite.scale = item.item_scale
		sprite.rotation_degrees = item.rotation_degrees
		if slot == Constants.CosmeticSlot.HEAD:
			left_ear.visible = not item.hide_ears
			right_ear.visible = not item.hide_ears
