extends BaseDialog

# --- Constants ---

const TILE: PackedScene = preload("res://components/ui/ui_catalog_tile.tscn")
const SKILL_CARD: PackedScene = preload("res://components/ui/dialog_codex/ui_codex_skill_card.tscn")
const TOPIC_ROW: PackedScene = preload("res://components/ui/dialog_codex/ui_learning_topic_row.tscn")

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var close_button: Button = %CloseButton
@onready var tabs: TabContainer = %Tabs
@onready var topic_entries: VBoxContainer = %TopicEntries
@onready var entries: VBoxContainer = %Entries
@onready var enemy_name: Label = %EnemyName
@onready var enemy_portrait: TextureRect = %EnemyPortrait
@onready var health: Label = %Health
@onready var attack: Label = %Attack
@onready var defense: Label = %Defense
@onready var enemy_description: Label = %EnemyDescription
@onready var unknown_skills_section: PanelContainer = %UnknownSkillsSection
@onready var skills: VBoxContainer = %Skills
@onready var entry_scroll: ScrollContainer = %EntryScroll
@onready var magic: SkillParameter = %Magic
@onready var magic_defense: SkillParameter = %MagicDefense

# --- State ---

var _buttons: Dictionary[String, CatalogTile] = {}
var _zone_labels: Array[Label] = []
var _selection: ButtonGroup = ButtonGroup.new()
var _selected_id: String = ""
var _topic_rows: Dictionary[String, LearningTopicRow] = {}
var _campaign: CampaignData
var _encountered: Array[String] = []
var _ratings: Dictionary[String, Constants.LevelState] = {}


# --- Lifecycle ---

func _ready() -> void:
	close_button.pressed.connect(func() -> void: close_dialog({}))
	tabs.set_tab_title(0, "Противники")
	tabs.set_tab_title(1, "Темы")
	var enemies: Dictionary[String, EnemyData] = DR.data.enemies
	for zone: ZoneData in PD.campaign.zones:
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
		for enemy_id: String in enemies:
			var enemy: EnemyData = enemies[enemy_id]
			if enemy.zone_id != zone.id:
				continue
			var button: CatalogTile = TILE.instantiate()
			button.custom_minimum_size = Vector2(82, 82)
			button.button_group = _selection
			grid.add_child(button)
			button.pressed.connect(_on_entry_pressed.bind(enemy_id))
			_buttons[enemy_id] = button
			if _selected_id.is_empty() and PD.campaign.encountered_enemy_ids.has(enemy_id):
				_selected_id = enemy_id
	if _selected_id.is_empty():
		_selected_id = _buttons.keys()[0]
	for level: CampaignLevelData in PD.campaign.all_levels():
		var topic: LearningTopic = PD.campaign.learning_topic(level)
		if topic == null or _topic_rows.has(topic.id):
			continue
		var row: LearningTopicRow = TOPIC_ROW.instantiate()
		topic_entries.add_child(row)
		_topic_rows[topic.id] = row
	SB.player_changed.connect(_on_player_changed)
	_refresh()


# --- Handlers ---

func _on_player_changed() -> void:
	if is_inside_tree() and (_campaign != PD.campaign or _encountered != PD.campaign.encountered_enemy_ids
			or _ratings != PD.campaign.level_ratings):
		_refresh()


func _on_entry_pressed(id: String) -> void:
	_show_entry(id)

# --- Public ---

func set_data(_data: Dictionary) -> void:
	tabs.current_tab = 0
	close_button.grab_focus()

# --- Private ---

func _refresh() -> void:
	_campaign = PD.campaign
	_encountered = _campaign.encountered_enemy_ids.duplicate()
	_ratings = _campaign.level_ratings.duplicate()
	for index: int in PD.campaign.zones.size():
		var zone: ZoneData = PD.campaign.zones[index]
		_zone_labels[index].text = zone.display_name if PD.campaign.is_zone_unlocked(index) else "???"
	var enemies: Dictionary[String, EnemyData] = DR.data.enemies
	for id: String in _buttons:
		var enemy: EnemyData = enemies[id]
		var button: CatalogTile = _buttons[id]
		var art: Texture2D = button.artwork.texture
		if art == null:
			art = _portrait(enemy.texture)
		button.configure(art, enemy.display_name, not PD.campaign.encountered_enemy_ids.has(id))
	_show_entry(_selected_id)
	_refresh_topics()


func _portrait(texture: Texture2D) -> AtlasTexture:
	var portrait: AtlasTexture = AtlasTexture.new()
	portrait.atlas = texture
	portrait.region = texture.get_image().get_used_rect()
	return portrait


func _refresh_topics() -> void:
	var available: Dictionary[String, bool] = {}
	for level: CampaignLevelData in PD.campaign.all_levels():
		var topic: LearningTopic = PD.campaign.learning_topic(level)
		if topic != null and PD.campaign.is_level_unlocked(level.id):
			available[topic.id] = true
	for id: String in _topic_rows:
		_topic_rows[id].configure(DR.topic_by_id(id), PD.player.question_progress, available.has(id))


func _show_entry(id: String) -> void:
	_selected_id = id
	var discovered: bool = PD.campaign.encountered_enemy_ids.has(id)
	var enemy: EnemyData = DR.enemy_by_id(id) if discovered else null
	_buttons[id].set_pressed_no_signal(true)
	enemy_name.text = enemy.display_name if discovered else "???"
	enemy_portrait.texture = _buttons[id].artwork.texture
	enemy_portrait.self_modulate = Color.WHITE if discovered else Color.BLACK
	health.text = str(enemy.max_health) if discovered else "???"
	attack.text = str(enemy.strength) if discovered else "???"
	defense.text = str(enemy.physical_defense) if discovered else "???"
	_show_stat(magic, Constants.CombatStat.MAGIC, enemy.magic if discovered else 0, discovered)
	_show_stat(magic_defense, Constants.CombatStat.MAGIC_DEFENSE, enemy.magic_defense if discovered else 0, discovered)
	health.accessibility_name = "Здоровье: " + health.text
	attack.accessibility_name = "Сила: " + attack.text
	defense.accessibility_name = "Физическая защита: " + defense.text
	enemy_description.text = enemy.description if discovered else "???"
	enemy_description.visible = not enemy_description.text.is_empty()
	unknown_skills_section.visible = not discovered
	skills.visible = discovered and not enemy.skills.is_empty()
	entry_scroll.scroll_vertical = 0
	for child: Node in skills.get_children():
		skills.remove_child(child)
		child.queue_free()
	if discovered:
		for skill: SkillData in enemy.skills:
			var card: SkillDescription = SKILL_CARD.instantiate()
			skills.add_child(card)
			card.configure(skill, enemy.strength, {Constants.CombatStat.MAGIC: enemy.magic}, true, true)


func _show_stat(row: SkillParameter, stat: Constants.CombatStat, value: int, known: bool) -> void:
	var text: String = str(value) if known else "???"
	row.configure({"icon": SkillText.stat_icon(stat), "value": text,
		"meaning": SkillText.stat_name(stat) + ": " + text, "effect_id": "", "metric": "stat"})
