extends BaseDialog

# --- Constants ---

const TAG: PackedScene = preload("res://components/ui/topic_tag.tscn")

# --- @onready ---

@onready var close_button: Button = %CloseButton
@onready var play_button: Button = %PlayButton
@onready var topic_tags: HFlowContainer = %TopicTags
@onready var best_stars: StarRating = %BestStars
@onready var level_title: Label = %LevelTitle
@onready var level_description: Label = %LevelDescription
@onready var unlock_label: Label = %UnlockLabel

# --- State ---

var _level: CampaignLevelData
var _zone: ZoneData


# --- Lifecycle ---

func _ready() -> void:
	close_button.pressed.connect(func() -> void: close_dialog({}))
	play_button.pressed.connect(_on_play_pressed)
	SB.profile_changed.connect(_on_profile_changed)
	close_button.grab_focus()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		close_dialog({})

# --- Handlers ---

func _on_profile_changed() -> void:
	if is_inside_tree():
		_refresh()


func _on_play_pressed() -> void:
	if _level != null and PD.profile.is_level_unlocked(_level.id, DR.campaign):
		close_dialog({"level_id": _level.id})

# --- Public ---

func set_data(data: Dictionary) -> void:
	_level = data.get("level") as CampaignLevelData
	_zone = data.get("zone") as ZoneData
	if _level == null and _zone == null:
		close_dialog.call_deferred({})
		return
	_refresh()


# --- Private ---


func _refresh() -> void:
	if _closing:
		return
	if _level != null:
		var zone: ZoneData = DR.zone_for_level(_level.id)
		if PD.profile.is_zone_unlocked(DR.campaign.zones.find(zone), DR.campaign):
			_show_level()
		else:
			_show_zone_gate(zone)
	elif _zone != null:
		if PD.profile.is_zone_unlocked(DR.campaign.zones.find(_zone), DR.campaign):
			close_dialog.call_deferred({})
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
	play_button.hide()
	play_button.disabled = true
	unlock_label.show()
	var prerequisite: ZoneData = PD.profile.incomplete_zone_before(DR.campaign.zones.find(zone), DR.campaign)
	unlock_label.text = "Нужно %d ★, собрано %d ★." % [zone.required_stars, PD.profile.total_stars()]
	if prerequisite != null:
		level_description.text = "Пройди «%s»: %d/%d." % [_zone_title(prerequisite),
			PD.profile.completed_levels(prerequisite), prerequisite.levels.size()]
	level_description.visible = not level_description.text.is_empty()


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
