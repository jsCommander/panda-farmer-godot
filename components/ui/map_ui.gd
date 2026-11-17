class_name MapUI extends LevelUI

signal shop_requested
signal skills_requested
signal codex_requested
signal card_closed
signal play_requested

const TAG: PackedScene = preload("res://components/ui/topic_tag.tscn")

var _card_anchor: Control

@onready var canvas: Control = %MapCanvas
@onready var card: PanelContainer = %LevelCard


func _ready() -> void:
	super._ready()
	%ShopButton.pressed.connect(shop_requested.emit)
	%SkillsButton.pressed.connect(skills_requested.emit)
	%CodexButton.pressed.connect(codex_requested.emit)
	%CloseButton.pressed.connect(card_closed.emit)
	%PlayButton.pressed.connect(play_requested.emit)
	card.resized.connect(_position_card)
	card.minimum_size_changed.connect(_resize_card)
	canvas.resized.connect(_position_card)
	%WalletPanel.minimum_size_changed.connect(%WalletPanel.reset_size)
	SB.profile_changed.connect(_refresh_wallet)
	SB.save_failed.connect(_on_save_failed)
	hide_card()
	%SaveErrorPlate.hide()
	_refresh_wallet()


func _process(_delta: float) -> void:
	_position_card()


func contains_pointer(point: Vector2) -> bool:
	for control: Control in [%Actions, %WalletPanel, card]:
		if control.is_visible_in_tree():
			var local_point: Vector2 = control.get_global_transform_with_canvas().affine_inverse() * point
			if Rect2(Vector2.ZERO, control.size).has_point(local_point):
				return true
	return false


func is_card_visible() -> bool:
	return card.visible


func hide_card() -> void:
	_card_anchor = null
	card.hide()


func show_level(level: CampaignLevelData, marker: LevelMarker) -> void:
	_card_anchor = marker
	var unlocked: bool = PD.profile.is_level_unlocked(level.id, DR.campaign)
	%TopicTags.visible = unlocked
	%BestStars.visible = unlocked
	%PlayButton.show()
	%LevelTitle.text = _level_title(level)
	%LevelDescription.text = level.description if unlocked else ""
	%LevelDescription.visible = unlocked
	_set_tags(level.topic_tag if unlocked else "")
	%BestStars.value = PD.profile.stars.get(level.id, 0)
	%PlayButton.disabled = not unlocked
	%UnlockLabel.visible = not unlocked
	if not unlocked:
		var zone: ZoneData = DR.zone_for_level(level.id)
		var prerequisite: ZoneData = PD.profile.incomplete_zone_before(DR.campaign.zones.find(zone), DR.campaign)
		if prerequisite != null:
			%UnlockLabel.text = "Пройди «%s»: %d/%d. Нужно %d ★, собрано %d ★." % [
				_zone_title(prerequisite), PD.profile.completed_levels(prerequisite), prerequisite.levels.size(),
				zone.required_stars, PD.profile.total_stars()]
		elif PD.profile.total_stars() < zone.required_stars:
			%UnlockLabel.text = "Нужно %d ★, собрано %d ★." % [zone.required_stars, PD.profile.total_stars()]
		else:
			var previous: CampaignLevelData = zone.levels[zone.levels.find(level) - 1]
			%UnlockLabel.text = "Сначала пройди «%s»." % _level_title(previous)
	card.show()
	_resize_card.call_deferred()


func show_zone_gate(zone: ZoneData) -> void:
	_card_anchor = null
	%LevelTitle.text = _zone_title(zone)
	%LevelDescription.text = ""
	%TopicTags.hide()
	%BestStars.hide()
	%PlayButton.hide()
	%UnlockLabel.show()
	var prerequisite: ZoneData = PD.profile.incomplete_zone_before(DR.campaign.zones.find(zone), DR.campaign)
	%UnlockLabel.text = "Нужно %d ★, собрано %d ★." % [zone.required_stars, PD.profile.total_stars()]
	if prerequisite != null:
		%LevelDescription.text = "Пройди «%s»: %d/%d." % [_zone_title(prerequisite),
			PD.profile.completed_levels(prerequisite), prerequisite.levels.size()]
	%LevelDescription.visible = not %LevelDescription.text.is_empty()
	card.show()
	_resize_card()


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


func _resize_card() -> void:
	if not card.visible:
		return
	# Wrapped labels may change height after becoming visible. Shrink again when
	# their layout settles instead of retaining a transient oversized panel.
	card.reset_size()
	_position_card()


func _position_card() -> void:
	if not card.visible:
		return
	var point: Vector2 = canvas.size * 0.5
	if is_instance_valid(_card_anchor):
		point = canvas.get_global_transform_with_canvas().affine_inverse() * _card_anchor.get_global_transform_with_canvas() * (_card_anchor.size * 0.5)
	var desired_x: float = point.x + 84.0
	if desired_x + card.size.x > canvas.size.x - 32.0:
		desired_x = point.x - 84.0 - card.size.x
	card.position = Vector2(clampf(desired_x, 32.0, maxf(32.0, canvas.size.x - card.size.x - 32.0)),
		clampf(point.y - card.size.y * 0.5, 144.0,
			maxf(144.0, canvas.size.y - card.size.y - 32.0)))


func _refresh_wallet() -> void:
	%MapCoins.text = str(PD.profile.coins)
	%MapStars.text = str(PD.profile.total_stars())


func _on_save_failed(reason: String) -> void:
	%SaveError.text = "Не удалось сохранить прогресс"
	%SaveError.tooltip_text = reason
	%SaveErrorPlate.show()
