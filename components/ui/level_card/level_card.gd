class_name MapLevelCard extends VBoxContainer

# --- Constants ---

const TAG: PackedScene = preload("res://components/ui/topic_tag.tscn")
const REWARD: PackedScene = preload("res://components/ui/level_card/level_reward.tscn")

# --- Signals ---

signal close_requested
signal play_requested(level_id: String)

# --- @onready ---

@onready var close_button: Button = %CloseButton
@onready var play_button: Button = %PlayButton
@onready var topic_tags: HFlowContainer = %TopicTags
@onready var best_stars: StarRating = %BestStars
@onready var level_title: Label = %LevelTitle
@onready var level_description: Label = %LevelDescription
@onready var unlock_label: Label = %UnlockLabel
@onready var rewards_section: VBoxContainer = %RewardsSection
@onready var rewards: HBoxContainer = %Rewards

# --- State ---

var _level: CampaignLevelData
var _zone: ZoneData


# --- Lifecycle ---

func _ready() -> void:
	close_button.pressed.connect(close_requested.emit)
	play_button.pressed.connect(_on_play_pressed)
	SB.profile_changed.connect(_on_profile_changed)

# --- Handlers ---

func _on_profile_changed() -> void:
	if is_inside_tree():
		_refresh()


func _on_play_pressed() -> void:
	if _level != null and PD.profile.is_level_unlocked(_level.id, DR.campaign):
		play_requested.emit(_level.id)

# --- Public ---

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
		var zone: ZoneData = DR.zone_for_level(_level.id)
		if PD.profile.is_zone_unlocked(DR.campaign.zones.find(zone), DR.campaign):
			_show_level()
		else:
			_show_zone_gate(zone)
	elif _zone != null:
		if PD.profile.is_zone_unlocked(DR.campaign.zones.find(_zone), DR.campaign):
			close_requested.emit()
			return
		_show_zone_gate(_zone)


func _show_level() -> void:
	var unlocked: bool = PD.profile.is_level_unlocked(_level.id, DR.campaign)
	topic_tags.visible = unlocked
	best_stars.visible = unlocked
	play_button.show()
	level_title.text = _level_title(_level)
	level_description.text = _level.description if unlocked else ""
	level_description.visible = unlocked
	_set_tags(_level.topic_tag if unlocked else "")
	best_stars.value = PD.profile.stars.get(_level.id, 0)
	rewards_section.visible = unlocked and not _level.all_unlocks().is_empty()
	_refresh_rewards()
	play_button.disabled = not unlocked
	unlock_label.visible = not unlocked
	if unlocked:
		return
	var zone: ZoneData = DR.zone_for_level(_level.id)
	var previous: CampaignLevelData = zone.levels[zone.levels.find(_level) - 1]
	unlock_label.text = "Сначала пройди «%s»." % _level_title(previous)


func _show_zone_gate(zone: ZoneData) -> void:
	level_title.text = _zone_title(zone)
	level_description.text = ""
	topic_tags.hide()
	_set_tags("")
	best_stars.hide()
	rewards_section.hide()
	play_button.hide()
	play_button.disabled = true
	unlock_label.show()
	var prerequisite: ZoneData = PD.profile.incomplete_zone_before(DR.campaign.zones.find(zone), DR.campaign)
	unlock_label.text = "Пройди предыдущие зоны."
	if prerequisite != null:
		unlock_label.text = "Пройди «%s»: %d/%d." % [_zone_title(prerequisite),
			PD.profile.completed_levels(prerequisite), prerequisite.levels.size()]
	level_description.hide()


func _level_title(level: CampaignLevelData) -> String:
	if not PD.profile.is_level_unlocked(level.id, DR.campaign):
		return Constants.HIDDEN_MAP_TITLE
	return level.display_name


func _zone_title(zone: ZoneData) -> String:
	if not PD.profile.is_zone_unlocked(DR.campaign.zones.find(zone), DR.campaign):
		return Constants.HIDDEN_MAP_TITLE
	return zone.display_name


func _set_tags(text: String) -> void:
	for child: Node in topic_tags.get_children():
		topic_tags.remove_child(child)
		child.queue_free()
	for part: String in text.split(" · ", false):
		var tag: TopicTag = TAG.instantiate()
		topic_tags.add_child(tag)
		tag.configure(part)


func _refresh_rewards() -> void:
	for child: Node in rewards.get_children():
		rewards.remove_child(child)
		child.queue_free()
	if not rewards_section.visible:
		return
	for rating: int in range(2, 4):
		for content: BaseGameData in _level.unlocks_for_rating(rating):
			var icon: LevelReward = REWARD.instantiate()
			rewards.add_child(icon)
			icon.configure(content, rating, PD.profile.is_content_unlocked(content, DR.campaign))
