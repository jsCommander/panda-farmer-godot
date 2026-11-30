class_name LevelReward extends HBoxContainer

# --- @onready ---

@onready var artwork: TextureRect = %Artwork
@onready var reward_name: Label = %RewardName
@onready var availability: Label = %Availability

# --- Public ---

func configure(content: BaseGameData, unlocked: bool, owned: bool = false) -> void:
	var price: int = 0
	if content is ItemData:
		artwork.texture = content.texture
		reward_name.text = content.display_name
		price = content.price
	elif content is SkillData:
		artwork.texture = content.icon_texture
		reward_name.text = content.display_name
		price = content.price
	availability.text = ProgressionUtils.reward_availability(price, unlocked, owned)
	accessibility_name = "%s · %s" % [reward_name.text, availability.text]
