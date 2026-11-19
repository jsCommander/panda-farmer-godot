class_name LevelReward extends TextureRect

# --- Constants ---

const CONCEALED: ShaderMaterial = preload("res://resources/concealed_art.tres")

# --- @onready ---

@onready var check_badge: CheckBadge = %CheckBadge

# --- Public ---

func configure(reward: ContentRewardData, unlocked: bool, show_badge: bool = true) -> void:
	var title: String = ""
	if reward.content is CosmeticData:
		texture = reward.content.texture
		title = reward.content.display_name
	elif reward.content is SkillData:
		texture = reward.content.icon_texture
		title = reward.content.display_name
	material = null if unlocked else CONCEALED
	check_badge.visible = unlocked and show_badge
	check_badge.configure("Открыто")
	tooltip_text = "%s · %d★" % [title, reward.stars]
	accessibility_name = tooltip_text + (" · открыто" if unlocked else " · закрыто")
