class_name LevelReward extends HBoxContainer

# --- Constants ---

const CONCEALED: ShaderMaterial = preload("res://resources/concealed_art.tres")
const REVEAL_SHADER: Shader = preload("res://resources/reward_reveal.gdshader")

# --- Exports ---

@export var artwork_size: int = 192
@export var name_font_size: int = 40

# --- @onready ---

@onready var artwork: TextureRect = %Artwork
@onready var reward_name: Label = %RewardName
@onready var requirement: HBoxContainer = %Requirement
@onready var requirement_label: Label = %RequirementLabel

# --- Lifecycle ---

func _ready() -> void:
	artwork.custom_minimum_size = Vector2.ONE * artwork_size
	reward_name.add_theme_font_size_override(&"font_size", name_font_size)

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


func prepare_reveal() -> void:
	var effect: ShaderMaterial = ShaderMaterial.new()
	effect.shader = REVEAL_SHADER
	artwork.material = effect


func reveal_artwork(duration: float) -> void:
	var effect: ShaderMaterial = artwork.material as ShaderMaterial
	assert(effect != null and effect.shader == REVEAL_SHADER, "Prepare the reward silhouette before revealing it.")
	var animation: Tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	animation.tween_method(func(amount: float) -> void: effect.set_shader_parameter(&"reveal", amount), 0.0, 1.0, duration)
	animation.tween_callback(func() -> void: artwork.material = null)
