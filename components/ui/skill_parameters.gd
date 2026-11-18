class_name SkillParameters extends HFlowContainer

const PARAMETER: PackedScene = preload("res://components/ui/skill_parameter.tscn")


func configure(skill: SkillData, caster_attack: int = -1) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	for parameter: Dictionary in SkillText.parameters(skill, caster_attack):
		var row: HBoxContainer = PARAMETER.instantiate()
		add_child(row)
		row.get_node("Icon").texture = parameter.icon
		row.get_node("ParameterValue").text = parameter.value
		row.get_node("ParameterValue").accessibility_name = parameter.meaning
		row.tooltip_text = parameter.meaning
		row.set_meta("effect_id", parameter.effect_id)
		row.set_meta("metric", parameter.metric)
