class_name SkillDescription extends PanelContainer

# --- @onready ---

@onready var icon: TextureRect = %Icon
@onready var title: Label = %Title
@onready var skill_stats: SkillParameters = %SkillStats
@onready var behavior: Label = %Behavior

# --- Public ---

func configure(skill: SkillData, caster_attack: int = -1) -> void:
	icon.texture = skill.icon_texture
	title.text = skill.display_name
	skill_stats.configure(skill, caster_attack)
	behavior.text = SkillText.behavior(skill)
	behavior.visible = not behavior.text.is_empty()
