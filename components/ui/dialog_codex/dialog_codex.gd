extends BaseDialog

# --- Constants ---

const TILE: PackedScene = preload("res://components/ui/catalog_tile.tscn")
const SKILL_DESCRIPTION: PackedScene = preload("res://components/ui/skill_description.tscn")

# --- @onready ---

@onready var close_button: Button = %CloseButton
@onready var entries: VBoxContainer = %Entries
@onready var enemy_name: Label = %EnemyName
@onready var enemy_portrait: TextureRect = %EnemyPortrait
@onready var health: Label = %Health
@onready var attack: Label = %Attack
@onready var defense: Label = %Defense
@onready var enemy_description: Label = %EnemyDescription
@onready var unknown_skills_section: PanelContainer = %UnknownSkillsSection
@onready var skills: VBoxContainer = %Skills
@onready var details_scroll: ScrollContainer = %DetailsScroll
@onready var skills_scroll: ScrollContainer = %SkillsScroll

# --- State ---

var _buttons: Dictionary[String, CatalogTile] = {}
var _zone_labels: Array[Label] = []
var _selection: ButtonGroup = ButtonGroup.new()
var _selected_id: String = ""


# --- Lifecycle ---

func _ready() -> void:
	close_button.pressed.connect(func() -> void: close_dialog({}))
	for zone: ZoneData in DR.campaign.zones:
		var group: VBoxContainer = VBoxContainer.new()
		group.add_theme_constant_override("separation", 6)
		entries.add_child(group)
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
			button.pressed.connect(_on_entry_pressed.bind(enemy.id))
			_buttons[enemy.id] = button
			if _selected_id.is_empty() and PD.profile.encountered_enemies.has(enemy.id):
				_selected_id = enemy.id
	if _selected_id.is_empty():
		_selected_id = _buttons.keys()[0]
	SB.profile_changed.connect(_on_profile_changed)
	_refresh()
	close_button.grab_focus()


# --- Handlers ---

func _on_profile_changed() -> void:
	if is_inside_tree() and not _closing:
		_refresh()


func _on_entry_pressed(id: String) -> void:
	_show_entry(id)

# --- Private ---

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
	enemy_name.text = enemy.display_name if discovered else "???"
	enemy_portrait.texture = enemy.texture
	enemy_portrait.self_modulate = Color.WHITE if discovered else Color.BLACK
	health.text = str(enemy.max_health) if discovered else "???"
	attack.text = str(enemy.attack) if discovered else "???"
	defense.text = str(enemy.defense) if discovered else "???"
	health.accessibility_name = "Здоровье: " + health.text
	attack.accessibility_name = "Атака: " + attack.text
	defense.accessibility_name = "Защита: " + defense.text
	enemy_description.text = enemy.description if discovered else "???"
	enemy_description.visible = not enemy_description.text.is_empty()
	unknown_skills_section.visible = not discovered
	skills.visible = discovered and not enemy.skills.is_empty()
	details_scroll.scroll_vertical = 0
	skills_scroll.scroll_vertical = 0
	for child: Node in skills.get_children():
		skills.remove_child(child)
		child.queue_free()
	if discovered:
		for skill: SkillData in enemy.skills:
			var row: SkillDescription = SKILL_DESCRIPTION.instantiate()
			skills.add_child(row)
			row.configure(skill, enemy.attack)
