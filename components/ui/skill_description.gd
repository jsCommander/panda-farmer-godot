class_name SkillDescription extends PanelContainer


func configure(skill: SkillData, caster_attack: int = -1) -> void:
	%Icon.texture = skill.icon_texture
	%Title.text = skill.display_name
	%SkillStats.configure(skill, caster_attack)
	%Behavior.text = SkillText.behavior(skill)
	%Behavior.visible = not %Behavior.text.is_empty()
