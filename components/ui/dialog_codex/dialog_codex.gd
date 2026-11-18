extends BaseDialog

const TILE: PackedScene = preload("res://components/ui/catalog_tile.tscn")
const SKILL_DESCRIPTION: PackedScene = preload("res://components/ui/skill_description.tscn")

var _buttons: Dictionary[String, CatalogTile] = {}
var _zone_labels: Array[Label] = []
var _selection: ButtonGroup = ButtonGroup.new()
var _selected_id: String = ""


func _ready() -> void:
	%CloseButton.pressed.connect(func() -> void: close_dialog({}))
	for zone: ZoneData in DR.campaign.zones:
		var group: VBoxContainer = VBoxContainer.new()
		group.add_theme_constant_override("separation", 6)
		%Entries.add_child(group)
		var heading: Label = Label.new()
		heading.name = "ZoneName"
		heading.theme_type_variation = &"Heading"
		heading.add_theme_font_size_override("font_size", 28)
		group.add_child(heading)
		_zone_labels.append(heading)
		var grid: GridContainer = GridContainer.new()
		grid.columns = 7
		grid.add_theme_constant_override("h_separation", 8)
		group.add_child(grid)
		for enemy: CombatantData in DR.zone_enemies(zone):
			var button: CatalogTile = TILE.instantiate()
			button.custom_minimum_size = Vector2(82, 82)
			button.button_group = _selection
			grid.add_child(button)
			button.pressed.connect(_show_entry.bind(enemy.id))
			_buttons[enemy.id] = button
			if _selected_id.is_empty() and PD.profile.encountered_enemies.has(enemy.id):
				_selected_id = enemy.id
	if _selected_id.is_empty():
		_selected_id = _buttons.keys()[0]
	SB.profile_changed.connect(_refresh)
	_refresh()
	%CloseButton.grab_focus()


func _refresh() -> void:
	for index: int in DR.campaign.zones.size():
		var zone: ZoneData = DR.campaign.zones[index]
		_zone_labels[index].text = zone.display_name if PD.profile.is_zone_unlocked(index, DR.campaign) else "???"
	for id: String in _buttons:
		var enemy: CombatantData = DR.enemies[id]
		_buttons[id].configure(enemy.texture, enemy.display_name, not PD.profile.encountered_enemies.has(id))
	_show_entry(_selected_id)


func _show_entry(id: String) -> void:
	_selected_id = id
	var enemy: CombatantData = DR.enemies[id]
	var discovered: bool = PD.profile.encountered_enemies.has(id)
	_buttons[id].set_pressed_no_signal(true)
	%EnemyName.text = enemy.display_name if discovered else "???"
	%EnemyPortrait.texture = enemy.texture
	%EnemyPortrait.self_modulate = Color.WHITE if discovered else Color.BLACK
	%Health.text = str(enemy.max_health) if discovered else "???"
	%Attack.text = str(enemy.attack) if discovered else "???"
	%Defense.text = str(enemy.defense) if discovered else "???"
	%Health.accessibility_name = "Здоровье: " + %Health.text
	%Attack.accessibility_name = "Атака: " + %Attack.text
	%Defense.accessibility_name = "Защита: " + %Defense.text
	%EnemyDescription.text = enemy.description if discovered else "???"
	%EnemyDescription.visible = not %EnemyDescription.text.is_empty()
	%UnknownSkillsSection.visible = not discovered
	%Skills.visible = discovered and not enemy.skills.is_empty()
	%DetailsScroll.scroll_vertical = 0
	%SkillsScroll.scroll_vertical = 0
	for child: Node in %Skills.get_children():
		%Skills.remove_child(child)
		child.queue_free()
	if discovered:
		for skill: SkillData in enemy.skills:
			var row: SkillDescription = SKILL_DESCRIPTION.instantiate()
			%Skills.add_child(row)
			row.configure(skill, enemy.attack)
