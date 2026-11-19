class_name SkillParameters extends HFlowContainer

# --- Constants ---

const PARAMETER: PackedScene = preload("res://components/ui/skill_parameter.tscn")


# --- Public ---

func configure(skill: SkillData, caster_attack: int = -1, stats: Dictionary[int, int] = {}, known: bool = true) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	var parameters: Array[Dictionary] = []
	if skill == null:
		return
	if known:
		parameters = SkillText.parameters(skill, caster_attack, stats)
	else:
		parameters.append({"icon": null, "value": "?", "meaning": "Эффекты скрыты",
			"effect_id": "", "metric": "unknown"})
	for parameter: Dictionary in parameters:
		var row: SkillParameter = PARAMETER.instantiate()
		add_child(row)
		row.configure(parameter)
