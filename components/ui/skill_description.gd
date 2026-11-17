class_name SkillDescription extends HBoxContainer


func configure(skill: SkillData) -> void:
	%Icon.texture = skill.icon_texture
	%Title.text = skill.display_name
	%Description.text = skill.description
