class_name SkillParameters extends VBoxContainer

# --- Constants ---

const PARAMETER: PackedScene = preload("res://components/ui/ui_skill_effect_row.tscn")


# --- Public ---

func configure(skill: SkillData, caster_attack: int = -1, stats: Dictionary[int, int] = {},
		known: bool = true, enemy_skill: bool = false) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	hide()
	if skill == null or not known:
		return
	var parameters: Array[Dictionary] = SkillText.parameters(skill, caster_attack, stats, enemy_skill)
	visible = not parameters.is_empty()
	for parameter: Dictionary in parameters:
		var row: SkillEffectRow = PARAMETER.instantiate()
		add_child(row)
		row.configure(parameter)
