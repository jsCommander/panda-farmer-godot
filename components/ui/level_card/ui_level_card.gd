class_name MapLevelCard extends VBoxContainer

# --- Constants ---

const TAG: PackedScene = preload("res://components/ui/ui_topic_tag.tscn")
const REWARD: PackedScene = preload("res://components/ui/level_card/ui_level_reward.tscn")
const CATALOG: MapCatalog = preload("res://game_data/catalog/map_catalog.tres")

# --- Signals ---

signal close_requested
signal play_requested(level_id: String)

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var close_button: Button = %CloseButton
@onready var play_button: Button = %PlayButton
@onready var topic_tags: HFlowContainer = %TopicTags
@onready var best_result: LevelAchievement = %BestResult
@onready var level_title: Label = %LevelTitle
@onready var learning_title: Label = %LearningTitle
@onready var learning_summary: Label = %LearningSummary
@onready var unlock_alert: UIAlert = %UnlockAlert
@onready var rewards_section: VBoxContainer = %RewardsSection
@onready var rewards: HBoxContainer = %Rewards

# --- State ---

var _level: CampaignLevelData
var _zone: ZoneData


# --- Lifecycle ---

func _ready() -> void:
	close_button.pressed.connect(close_requested.emit)
	play_button.pressed.connect(_on_play_pressed)
	SB.player_changed.connect(_on_player_changed)

# --- Handlers ---

func _on_player_changed() -> void:
	if is_inside_tree():
		_refresh()


func _on_play_pressed() -> void:
	if _level != null and PD.campaign.is_level_unlocked(_level.id):
		play_requested.emit(_level.id)

# --- Public ---

func clear() -> void:
	_level = null
	_zone = null


func show_level(level: CampaignLevelData) -> void:
	_level = level
	_zone = null
	_refresh()


func show_zone_gate(zone: ZoneData) -> void:
	_level = null
	_zone = zone
	_refresh()


# --- Private ---


func _refresh() -> void:
	if not is_node_ready():
		return
	if _level != null:
		_level = PD.campaign.level_by_id(_level.id)
		if _level == null:
			close_requested.emit()
			return
		var zone: ZoneData = PD.campaign.zone_for_level(_level.id)
		if PD.campaign.is_zone_available(zone):
			_show_level()
		else:
			_show_zone_gate(zone)
	elif _zone != null:
		if PD.campaign.is_zone_available(_zone):
			close_requested.emit()
			return
		_show_zone_gate(_zone)


func _show_level() -> void:
	var state: Constants.LevelState = PD.campaign.level_state(_level.id)
	var unlocked: bool = state != Constants.LevelState.LOCKED
	var topic: LearningTopic = PD.campaign.learning_topic(_level)
	level_title.text = LearningText.level_title(_level, topic)
	learning_title.text = ""
	learning_summary.text = ""
	var tags: Array[Constants.LearningTag] = []
	var review_zone: ZoneData = PD.campaign.review_zone_for_hall(_level)
	if topic != null:
		learning_title.text = topic.title
		learning_summary.text = topic.description
		tags = topic.tags
	elif review_zone != null:
		learning_title.text = "Повторение: " + review_zone.display_name
	elif _level.is_boss:
		learning_title.text = "Повторение тем зоны"
		learning_summary.text = "Случайные вопросы из всех тем этой зоны. Повтори пройденный материал выбранного курса."
		tags = [Constants.LearningTag.REVIEW]
	learning_title.visible = not learning_title.text.is_empty() and learning_title.text != level_title.text
	learning_summary.visible = not learning_summary.text.is_empty()
	_set_tags(tags)
	best_result.value = state
	best_result.visible = state == Constants.LevelState.GOLD
	_refresh_rewards()
	play_button.visible = unlocked
	play_button.disabled = not unlocked
	unlock_alert.visible = not unlocked
	if unlocked:
		return
	var zone: ZoneData = PD.campaign.zone_for_level(_level.id)
	var index: int = zone.levels.find(_level)
	if zone == PD.campaign.library_zone:
		unlock_alert.configure(UIAlert.Kind.WARNING, "Уровень закрыт", "Сначала пройди зал %d." % index)
		return
	var previous: CampaignLevelData = zone.levels[index - 1]
	unlock_alert.configure(UIAlert.Kind.WARNING, "Уровень закрыт",
		"Сначала пройди «%s»." % LearningText.level_title(previous, PD.campaign.learning_topic(previous)))


func _show_zone_gate(zone: ZoneData) -> void:
	level_title.text = _zone_title(zone)
	learning_title.text = ""
	learning_title.hide()
	learning_summary.text = ""
	learning_summary.hide()
	_set_tags([])
	best_result.hide()
	rewards_section.hide()
	play_button.hide()
	play_button.disabled = true
	if not PD.campaign.has_zone_lessons(zone):
		unlock_alert.configure(UIAlert.Kind.WARNING, "Продолжение курса готовится",
			"Для этого острова ещё нет заданий на выбранном языке. Пройденное сохранится.")
		return
	var prerequisite: ZoneData = PD.campaign.incomplete_zone_before(PD.campaign.zones.find(zone))
	var requirement: String = "Пройди предыдущие зоны."
	if prerequisite != null:
		requirement = "Пройди «%s»: %d/%d." % [_zone_title(prerequisite),
			PD.campaign.completed_levels(prerequisite), prerequisite.levels.size()]
	unlock_alert.configure(UIAlert.Kind.WARNING, "Остров закрыт", requirement)


func _zone_title(zone: ZoneData) -> String:
	if not PD.campaign.is_zone_unlocked(PD.campaign.zones.find(zone)):
		return Constants.HIDDEN_MAP_TITLE
	return zone.display_name


func _set_tags(tags: Array[Constants.LearningTag]) -> void:
	for child: Node in topic_tags.get_children():
		topic_tags.remove_child(child)
		child.queue_free()
	for value: Constants.LearningTag in tags:
		if value in [Constants.LearningTag.ENGLISH, Constants.LearningTag.GEORGIAN]:
			continue
		var tag: TopicTag = TAG.instantiate()
		topic_tags.add_child(tag)
		tag.configure(value)
	topic_tags.visible = topic_tags.get_child_count() > 0


func _refresh_rewards() -> void:
	for child: Node in rewards.get_children():
		rewards.remove_child(child)
		child.queue_free()
	var content: BaseGameData = _level.reward
	rewards.visible = content != null
	rewards_section.visible = rewards.visible
	if content == null:
		return
	var icon: LevelReward = REWARD.instantiate()
	rewards.add_child(icon)
	var owned: bool = PD.campaign.owned_item_ids.has(content.id) if content is ItemData \
		else PD.campaign.owned_skill_ids.has(content.id)
	var artwork: Texture2D = CATALOG.textures.get(content.texture_path) if content is ItemData else CATALOG.skill_icon(content)
	icon.configure(content, artwork, owned or PD.campaign.is_content_unlocked(content))
