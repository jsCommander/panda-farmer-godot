extends Control

const MARKER: PackedScene = preload("res://components/world/level_marker.tscn")

var _markers: Array[LevelMarker] = []
var _levels: Array[CampaignLevelData] = []
var _selected: CampaignLevelData
var _at_level: String = ""
var _travelling: bool = false


func _ready() -> void:
	SB.profile_changed.connect(_refresh)
	SB.save_failed.connect(_on_save_failed)
	%ShopButton.pressed.connect(func() -> void:
		_close_card()
		SB.shop_requested.emit())
	%SkillsButton.pressed.connect(func() -> void:
		_close_card()
		SB.loadout_requested.emit())
	%CloseButton.pressed.connect(_close_card)
	%PlayButton.pressed.connect(_play)
	%LevelCard.resized.connect(_position_card)
	%LevelCard.minimum_size_changed.connect(_resize_card)
	resized.connect(_position_card)
	%LevelCard.hide()
	%SaveError.hide()
	_levels = DR.campaign.all_levels()
	for zone: ZoneData in DR.campaign.zones:
		# Every zone contributes one independent island to the SAME world canvas.
		if zone.island_texture != null:
			var island: TextureRect = TextureRect.new()
			island.name = zone.id
			island.texture = zone.island_texture
			island.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			island.position = zone.island_rect.position
			island.size = zone.island_rect.size
			island.mouse_filter = Control.MOUSE_FILTER_IGNORE
			%Islands.add_child(island)
		var label: Label = Label.new()
		label.text = zone.display_name
		label.position = zone.map_position
		label.theme_type_variation = &"MapHeading"
		label.add_theme_color_override("font_color", zone.color.darkened(0.38))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		%ZoneNames.add_child(label)
		# Keep unlock messages and numeric star counters in the straight UI font.
		var status: Label = Label.new()
		status.name = "Status"
		status.position.y = label.get_minimum_size().y + 4.0
		status.theme_type_variation = &"OverlayText"
		status.add_theme_font_size_override("font_size", 22)
		status.add_theme_color_override("font_color", zone.color.darkened(0.38))
		status.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_child(status)
		for level: CampaignLevelData in zone.levels:
			var marker: LevelMarker = MARKER.instantiate()
			%Markers.add_child(marker)
			marker.configure(level, zone.color)
			marker.level_selected.connect(_on_level_selected)
			_markers.append(marker)
	var current: CampaignLevelData = DR.level_by_id(PD.profile.last_level)
	if current == null:
		current = _levels[0]
	_at_level = current.id
	%PandaAnchor.place(current.map_position)
	_refresh()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_close_card()


func _on_level_selected(id: String) -> void:
	var destination: CampaignLevelData = DR.level_by_id(id)
	if destination == null:
		return
	%LevelCard.hide()
	_selected = destination
	for marker: LevelMarker in _markers:
		marker.set_selected(marker.level == destination)
	var points: Array[Vector2] = []
	if _travelling:
		# Rejoin the route at the nearest location when the destination changes mid-trip.
		var nearest: float = INF
		for level: CampaignLevelData in _levels:
			var distance: float = (%PandaAnchor.position - Vector2(-42, -3)).distance_squared_to(level.map_position)
			if distance < nearest:
				nearest = distance
				_at_level = level.id
		points.append(DR.level_by_id(_at_level).map_position)
	var from: int = _levels.find(DR.level_by_id(_at_level))
	var to: int = _levels.find(destination)
	var step: int = 1 if to > from else -1
	if from != to:
		for index: int in range(from + step, to + step, step):
			points.append(_levels[index].map_position)
	else:
		points.append(destination.map_position)
	_travelling = true
	%PandaAnchor.travel(points, func() -> void:
		_at_level = id
		_travelling = false
		AM.play_ui_sfx(Constants.Sfx.EQUIP)
		if _selected == destination:
			_show_card())


func _show_card() -> void:
	%LevelTitle.text = _selected.display_name
	%LevelDescription.text = _selected.description
	%TopicLabel.text = _selected.topic_tag
	%BestStars.text = "Лучший результат: %s" % BattleBalance.stars_text(PD.profile.stars.get(_selected.id, 0))
	var unlocked: bool = PD.profile.is_level_unlocked(_selected.id, DR.campaign)
	%PlayButton.disabled = not unlocked
	%UnlockLabel.visible = not unlocked
	if not unlocked:
		var zone: ZoneData = DR.zone_for_level(_selected.id)
		var prerequisite: ZoneData = PD.profile.incomplete_zone_before(DR.campaign.zones.find(zone), DR.campaign)
		if prerequisite != null:
			%UnlockLabel.text = "Сначала пройди все уровни зоны «%s» хотя бы на 1 ★: %d/%d.\nДля новой зоны нужно %d ★ всего. Собрано: %d ★." % [
				prerequisite.display_name, PD.profile.completed_levels(prerequisite), prerequisite.levels.size(),
				zone.required_stars, PD.profile.total_stars()]
		elif PD.profile.total_stars() < zone.required_stars:
			%UnlockLabel.text = "Для зоны нужно %d ★. Собрано: %d ★, осталось: %d.\nУлучшай результаты в любых доступных уровнях." % [
				zone.required_stars, PD.profile.total_stars(), zone.required_stars - PD.profile.total_stars()]
		else:
			var previous: CampaignLevelData = zone.levels[zone.levels.find(_selected) - 1]
			%UnlockLabel.text = "Сначала победи в «%s». Достаточно одной звезды!" % previous.display_name
	var card: PanelContainer = %LevelCard
	card.show()
	_resize_card.call_deferred()


func _resize_card() -> void:
	if _selected == null or not %LevelCard.visible:
		return
	# Wrapped labels can change minimum height after becoming visible. Shrink again
	# when their layout settles, rather than retaining a transient oversized panel.
	%LevelCard.reset_size()
	_position_card()


func _position_card() -> void:
	if _selected == null or not %LevelCard.visible:
		return
	var card: PanelContainer = %LevelCard
	var desired_x: float = _selected.map_position.x + 84.0
	if desired_x + card.size.x > size.x - 32.0:
		desired_x = _selected.map_position.x - 84.0 - card.size.x
	card.position = Vector2(clampf(desired_x, 32.0, maxf(32.0, size.x - card.size.x - 32.0)),
		clampf(_selected.map_position.y - card.size.y * 0.5, 144.0,
			maxf(144.0, size.y - card.size.y - 32.0)))


func _play() -> void:
	if _selected != null and not _travelling and PD.profile.is_level_unlocked(_selected.id, DR.campaign):
		SB.level_requested.emit(_selected.id)


func _close_card() -> void:
	_selected = null
	%LevelCard.hide()
	for marker: LevelMarker in _markers:
		marker.set_selected(false)


func _refresh() -> void:
	%MapCoins.text = str(PD.profile.coins)
	%MapStars.text = str(PD.profile.total_stars())
	for index: int in DR.campaign.zones.size():
		var zone: ZoneData = DR.campaign.zones[index]
		var label: Label = %ZoneNames.get_child(index)
		label.text = zone.display_name
		var status: Label = label.get_node("Status")
		status.text = ""
		if not PD.profile.is_zone_unlocked(index, DR.campaign):
			if PD.profile.incomplete_zone_before(index, DR.campaign) != null:
				status.text = "Закрыто"
			else:
				status.text = "%d / %d ★" % [PD.profile.total_stars(), zone.required_stars]
		status.visible = not status.text.is_empty()
	for marker: LevelMarker in _markers:
		marker.refresh()
	%Route.configure(DR.campaign)
	if _selected != null and %LevelCard.visible:
		_show_card()


func _on_save_failed(reason: String) -> void:
	%SaveError.text = "Не удалось сохранить прогресс"
	%SaveError.tooltip_text = reason
	%SaveError.show()
