extends BaseDialog

const TAG: PackedScene = preload("res://components/ui/topic_tag.tscn")

var _level: CampaignLevelData
var _zone: ZoneData


func _ready() -> void:
	%CloseButton.pressed.connect(func() -> void: close_dialog({}))
	%PlayButton.pressed.connect(_play)
	SB.profile_changed.connect(_refresh)
	%CloseButton.grab_focus()


func set_data(data: Dictionary) -> void:
	_level = data.get("level") as CampaignLevelData
	_zone = data.get("zone") as ZoneData
	if _level == null and _zone == null:
		close_dialog.call_deferred({})
		return
	_refresh()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		close_dialog({})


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
	%TopicTags.visible = unlocked
	%BestStars.visible = unlocked
	%PlayButton.show()
	%LevelTitle.text = _level_title(_level)
	%LevelDescription.text = _level.description if unlocked else ""
	%LevelDescription.visible = unlocked
	_set_tags(_level.topic_tag if unlocked else "")
	%BestStars.value = PD.profile.stars.get(_level.id, 0)
	%PlayButton.disabled = not unlocked
	%UnlockLabel.visible = not unlocked
	if unlocked:
		return
	var zone: ZoneData = DR.zone_for_level(_level.id)
	var previous: CampaignLevelData = zone.levels[zone.levels.find(_level) - 1]
	%UnlockLabel.text = "Сначала пройди «%s»." % _level_title(previous)


func _show_zone_gate(zone: ZoneData) -> void:
	%LevelTitle.text = _zone_title(zone)
	%LevelDescription.text = ""
	%TopicTags.hide()
	_set_tags("")
	%BestStars.hide()
	%PlayButton.hide()
	%PlayButton.disabled = true
	%UnlockLabel.show()
	var prerequisite: ZoneData = PD.profile.incomplete_zone_before(DR.campaign.zones.find(zone), DR.campaign)
	%UnlockLabel.text = "Нужно %d ★, собрано %d ★." % [zone.required_stars, PD.profile.total_stars()]
	if prerequisite != null:
		%LevelDescription.text = "Пройди «%s»: %d/%d." % [_zone_title(prerequisite),
			PD.profile.completed_levels(prerequisite), prerequisite.levels.size()]
	%LevelDescription.visible = not %LevelDescription.text.is_empty()


func _play() -> void:
	if _level != null and PD.profile.is_level_unlocked(_level.id, DR.campaign):
		close_dialog({"level_id": _level.id})


func _level_title(level: CampaignLevelData) -> String:
	if not PD.profile.is_level_unlocked(level.id, DR.campaign):
		return Constants.HIDDEN_MAP_TITLE
	return level.display_name


func _zone_title(zone: ZoneData) -> String:
	if not PD.profile.is_zone_unlocked(DR.campaign.zones.find(zone), DR.campaign):
		return Constants.HIDDEN_MAP_TITLE
	return zone.display_name


func _set_tags(text: String) -> void:
	for child: Node in %TopicTags.get_children():
		%TopicTags.remove_child(child)
		child.queue_free()
	for part: String in text.split(" · ", false):
		var tag: PanelContainer = TAG.instantiate()
		tag.get_node("Text").text = part
		%TopicTags.add_child(tag)
