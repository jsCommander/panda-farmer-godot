extends BaseDialog

const SKILL_DESCRIPTION: PackedScene = preload("res://components/ui/skill_description.tscn")

var _entries: Array[String] = []
var _buttons: Dictionary[String, Button] = {}
var _selection: ButtonGroup = ButtonGroup.new()


func _ready() -> void:
	%CloseButton.pressed.connect(func() -> void: close_dialog({}))
	for id: String in DR.enemies:
		if PD.profile.encountered_enemies.has(id):
			_entries.append(id)
	%Empty.visible = _entries.is_empty()
	%Details.visible = not _entries.is_empty()
	%Pages.visible = not _entries.is_empty()
	for id: String in _entries:
		var enemy: CombatantData = DR.enemies[id]
		var button: Button = Button.new()
		button.text = enemy.display_name
		button.icon = enemy.texture
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 64)
		button.add_theme_font_size_override("font_size", 24)
		button.custom_minimum_size = Vector2(380, 96)
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.button_group = _selection
		button.pressed.connect(_show_entry.bind(id))
		%Entries.add_child(button)
		_buttons[id] = button
	if not _entries.is_empty():
		_show_entry(_entries[0])
	%CloseButton.grab_focus()


func _show_entry(id: String) -> void:
	var enemy: CombatantData = DR.enemies[id]
	_buttons[id].set_pressed_no_signal(true)
	%EnemyPortrait.texture = enemy.texture
	%EnemyName.text = enemy.display_name
	%Health.text = str(enemy.max_health)
	%Attack.text = str(enemy.attack)
	%Defense.text = str(enemy.defense)
	for child: Node in %Skills.get_children():
		%Skills.remove_child(child)
		child.queue_free()
	for skill: SkillData in enemy.skills:
		var row: SkillDescription = SKILL_DESCRIPTION.instantiate()
		%Skills.add_child(row)
		row.configure(skill)
