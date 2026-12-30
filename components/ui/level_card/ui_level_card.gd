class_name MapLevelCard extends VBoxContainer

# --- Constants ---

const TAG: PackedScene = preload("res://components/ui/ui_topic_tag.tscn")
const Loot = preload("res://components/ui/ui_loot.gd")
const REWARD: PackedScene = preload("res://components/ui/level_card/ui_level_reward.tscn")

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
@onready var loot: Loot = %Loot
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
	if _level != null and PD.campaign.can_start_battle(_level.id):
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
	var area: ZoneData = PD.campaign.zone_for_level(_level.id)
	var index: int = area.levels.find(_level)
	level_title.text = _level.opponent(index).display_name
	learning_title.visible = unlocked and index < CampaignData.LIEUTENANTS and not PD.campaign.is_zone_completed(area)
	if learning_title.visible:
		learning_title.text = PD.campaign.key_task(area, index)
	_set_tags([])
	best_result.value = state
	best_result.hide()
	rewards_section.hide()
	loot.configure(Crafting.region(area.id), 0, 0, 0, true, index < CampaignData.LIEUTENANTS and not PD.campaign.is_zone_completed(area))
	loot.visible = unlocked and _level.id != CampaignData.LIBRARY_KEEPER_ID
	learning_summary.hide()
	if unlocked and _level.id == CampaignData.LIBRARY_KEEPER_ID:
		_refresh_rewards()
	play_button.text = "В бой"
	play_button.visible = state == Constants.LevelState.UNLOCKED
	play_button.disabled = not play_button.visible
	unlock_alert.visible = not unlocked
	if unlocked:
		return
	unlock_alert.configure(UIAlert.Kind.WARNING, "Босс под охраной",
		"Ключи от ворот: %d/3. Победи стражей с ключами." % PD.campaign.defeated_lieutenants(area))


func _show_zone_gate(zone: ZoneData) -> void:
	loot.hide()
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
		requirement = "Забери координаты у босса на острове «%s»." % _zone_title(prerequisite)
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
	icon.configure(content, owned or PD.campaign.is_content_unlocked(content))
