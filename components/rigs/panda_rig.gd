@tool
class_name PandaRig extends Node2D

# --- Exports ---

@export var follow_profile: bool = true

# --- @onready ---

@onready var SB: GameSignalBus = null if Engine.is_editor_hint() else Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var DR: GameDataRegistry = null if Engine.is_editor_hint() else Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var PD: GamePlayerState = null if Engine.is_editor_hint() else Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var head_item: EquippedItem = %HeadItem
@onready var hand_item: EquippedItem = %HandItem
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
	var head: ItemData = DR.item_by_id(items.get(Constants.EquipmentSlotKind.HEAD, ""))
	var hand: ItemData = DR.item_by_id(items.get(Constants.EquipmentSlotKind.HAND, ""))
	head_item.equip(head)
	hand_item.equip(hand)
	left_ear.visible = head == null or not head.hide_ears
	right_ear.visible = left_ear.visible
	set_concealed_slot()


func set_concealed_slot(slot: int = -1) -> void:
	head_item.set_concealed(slot == Constants.EquipmentSlotKind.HEAD)
	hand_item.set_concealed(slot == Constants.EquipmentSlotKind.HAND)
