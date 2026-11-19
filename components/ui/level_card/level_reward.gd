class_name LevelReward extends TextureRect

# --- Constants ---

const CONCEALED: ShaderMaterial = preload("res://resources/concealed_art.tres")

# --- @onready ---

@onready var check_badge: CheckBadge = %CheckBadge

# --- Public ---

func configure(content: BaseGameData, rating: int, unlocked: bool, show_badge: bool = true) -> void:
	var title: String = ""
	if content is CosmeticData:
		texture = content.texture
		title = content.display_name
	elif content is SkillData:
		texture = content.icon_texture
		title = content.display_name
	material = null if unlocked else CONCEALED
	check_badge.visible = unlocked and show_badge
	check_badge.configure("Открыто")
	tooltip_text = "%s · %d★" % [title, rating]
	accessibility_name = tooltip_text + (" · открыто" if unlocked else " · закрыто")
