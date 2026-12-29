class_name LightCost extends HBoxContainer

# --- Constants ---

const LIGHT: Texture2D = preload("res://assets/images/effects/particles/light.png")

# --- Public ---

func configure(skill: SkillData) -> void:
	visible = skill != null and skill.slot != null and not skill.has_pet()
	if not visible:
		return
	var amount: int = skill.slot.threshold
	while get_child_count() < amount:
		var icon: TextureRect = TextureRect.new()
		icon.texture = LIGHT
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.custom_minimum_size = Vector2(32, 32)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)
	for index: int in get_child_count():
		(get_child(index) as TextureRect).visible = index < amount
	accessibility_name = "Свет: %d" % amount
	tooltip_text = accessibility_name
