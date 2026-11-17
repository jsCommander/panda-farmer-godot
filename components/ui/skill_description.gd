class_name SkillDescription extends HBoxContainer


func configure(skill: SkillData, caster_attack: int = -1) -> void:
	%Icon.texture = skill.icon_texture
	%Title.text = skill.display_name
	%Facts.text = SkillText.facts(skill, caster_attack)
