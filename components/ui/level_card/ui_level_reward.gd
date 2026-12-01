class_name LevelReward extends HBoxContainer

# --- Constants ---

const CONCEALED: ShaderMaterial = preload("res://resources/concealed_art.tres")

# --- @onready ---

@onready var artwork: TextureRect = %Artwork
@onready var reward_name: Label = %RewardName
@onready var requirement: HBoxContainer = %Requirement
@onready var requirement_label: Label = %RequirementLabel

# --- Lifecycle ---

func _ready() -> void:
	artwork.custom_minimum_size = Vector2.ONE * get_theme_constant(&"artwork_size", &"LevelReward")

# --- Public ---

func configure(content: BaseGameData, unlocked: bool, unlock_requirement: String = "") -> void:
	if content is ItemData:
		artwork.texture = content.texture
		reward_name.text = content.display_name
	elif content is SkillData:
		artwork.texture = content.icon_texture
		reward_name.text = content.display_name
	artwork.material = null if unlocked else CONCEALED
	requirement_label.text = unlock_requirement
	requirement.visible = not unlocked and not unlock_requirement.is_empty()
	accessibility_name = reward_name.text
	if requirement.visible:
		accessibility_name += ". " + unlock_requirement
