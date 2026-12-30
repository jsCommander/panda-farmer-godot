@tool
class_name PandaRig extends Node2D

# --- Constants ---

const CAST_SPEED: float = 2.78
const STRIKE_SPEED: float = 3.1

# --- Signals ---

signal contact
signal approach_changed(progress: float)

# --- Exports ---

@export var follow_profile: bool = true

# --- @onready ---

@onready var SB: GameSignalBus = null if Engine.is_editor_hint() else Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var DR: GameDataRegistry = null if Engine.is_editor_hint() else Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var PD: GamePlayerState = null if Engine.is_editor_hint() else Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var head_item: EquippedItem = %HeadItem
@onready var hand_item: EquippedItem = %HandItem
@onready var cuirass: EquippedItem = %Cuirass
@onready var boots: Array[EquippedItem] = [%NearBoot, %FarBoot]
@onready var left_ear: Sprite2D = %LeftEar
@onready var right_ear: Sprite2D = %RightEar
@onready var motion: Node2D = %Motion
@onready var chest: Bone2D = %Chest
@onready var near_thigh: Bone2D = %NearThigh
@onready var far_thigh: Bone2D = %FarThigh
@onready var grip: Bone2D = %Grip
@onready var hand_anchor: Node2D = %HandAnchor
@onready var holding: Polygon2D = %Holding
@onready var fingers: Sprite2D = %Fingers
@onready var free_arm: Polygon2D = %NearSleeve
@onready var spell_anchor: Marker2D = %SpellAnchor
@onready var player: AnimationPlayer = %AnimationPlayer
@onready var _weapon_mount: Transform2D = hand_anchor.transform

# --- State ---

var approach_progress: float = 0.0:
	set(value):
		approach_progress = value
		approach_changed.emit(value)
var _running: bool = false
var _armed: bool = false
var _hanging: bool = false
var _rest_pose: Tween

# --- Lifecycle ---

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	player.animation_finished.connect(_on_motion_finished)
	player.mixer_applied.connect(_on_pose_applied)
	set_running(false)
	if follow_profile:
		SB.player_changed.connect(_on_player_changed)
		_on_player_changed()


# --- Handlers ---

func _on_pose_applied() -> void:
	if _hanging:
		hand_item.global_rotation = global_rotation


func _on_player_changed() -> void:
	apply_items(PD.player.equipped_items())


func _on_motion_finished(_clip: StringName) -> void:
	set_running(_running)

# --- Public ---

func standing_point() -> Vector2:
	return motion.position


func set_running(value: bool) -> void:
	_running = value
	_set_grip(_armed)
	if value:
		_play_motion(&"run_armed" if _armed else &"run")
	else:
		_play_motion(&"idle_armed" if _armed else &"idle")


func set_seated(seated: bool) -> void:
	if _rest_pose != null:
		_rest_pose.kill()
	if not seated:
		chest.position.y = 0.0
		player.play(&"RESET")
		player.advance(0.0)
		set_running(false)
		return
	player.pause()
	_rest_pose = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	_rest_pose.tween_property(chest, "position:y", 32.0, 0.35)
	_rest_pose.tween_property(chest, "rotation", -0.12, 0.35)
	_rest_pose.tween_property(near_thigh, "rotation", 0.6, 0.35)
	_rest_pose.tween_property(far_thigh, "rotation", 0.28, 0.35)


func play_skill(skill: SkillData) -> void:
	_set_grip(true)
	if skill.panda_motion() == SkillData.Motion.CAST:
		_play_motion(&"cast", CAST_SPEED)
	else:
		_play_motion(&"attack", STRIKE_SPEED)


func strike() -> void:
	# A long frame can skip the entire contact pose.
	approach_changed.emit(1.0)
	contact.emit()


func release_spell() -> void:
	contact.emit()


func spell_origin() -> Vector2:
	return spell_anchor.global_position


func apply_items(items: Dictionary[int, String]) -> void:
	var head: ItemData = DR.item_by_id(items.get(Constants.EquipmentSlotKind.HEAD, ""))
	var hand: ItemData = DR.item_by_id(items.get(Constants.EquipmentSlotKind.HAND, ""))
	if hand == null and PD != null and PD.campaign != null and not PD.campaign.first_landing \
			and PlayerData.TWIG.id not in PD.campaign.owned_item_ids:
		hand = PlayerData.TWIG
	head_item.equip(head)
	hand_item.equip(hand)
	cuirass.equip(DR.item_by_id(items.get(Constants.EquipmentSlotKind.BODY, "")))
	for boot: EquippedItem in boots:
		boot.equip(DR.item_by_id(items.get(Constants.EquipmentSlotKind.FEET, "")))
	_hanging = hand != null and hand.hanging_grip != Vector2.ZERO
	hand_anchor.transform = _weapon_mount
	if _hanging:
		hand_anchor.position = Vector2.ZERO
		hand_anchor.scale = Vector2.ONE * 0.30
		hand_item.offset = hand.texture.get_size() * 0.5 - hand.hanging_grip
		hand_item.global_rotation = global_rotation
	if _armed != (hand != null):
		_armed = hand != null
		if player.current_animation not in [&"attack", &"cast"]:
			set_running(_running)
	left_ear.visible = head == null
	right_ear.visible = head == null
	set_concealed_slot()


func set_concealed_slot(slot: int = -1) -> void:
	head_item.set_concealed(slot == Constants.EquipmentSlotKind.HEAD)
	hand_item.set_concealed(slot == Constants.EquipmentSlotKind.HAND)
	cuirass.set_concealed(slot == Constants.EquipmentSlotKind.BODY)
	for boot: EquippedItem in boots:
		boot.set_concealed(slot == Constants.EquipmentSlotKind.FEET)

# --- Private ---

func _play_motion(clip: StringName, speed: float = 1.0) -> void:
	# Sparse clips leave unkeyed properties untouched, including interrupted casts.
	if player.current_animation != clip:
		player.play(&"RESET")
		player.advance(0.0)
	player.play(clip, -1.0, speed)
	player.advance(0.0)


func _set_grip(closed: bool) -> void:
	holding.visible = closed
	fingers.visible = closed
	free_arm.visible = not closed
