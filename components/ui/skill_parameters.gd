class_name SkillParameters extends HFlowContainer

# --- Constants ---

const PARAMETER: PackedScene = preload("res://components/ui/skill_parameter.tscn")


# --- Public ---

func configure(skill: SkillData, caster_attack: int = -1) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	for parameter: Dictionary in SkillText.parameters(skill, caster_attack):
		var row: SkillParameter = PARAMETER.instantiate()
		add_child(row)
		row.configure(parameter)
