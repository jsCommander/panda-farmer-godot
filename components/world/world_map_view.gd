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
	%LevelCard.hide()
	%SaveError.hide()
	_levels = DR.campaign.all_levels()
	for zone: ZoneData in DR.campaign.zones:
		var label: Label = Label.new()
		label.text = zone.display_name
		label.position = zone.map_position
		label.add_theme_font_size_override("font_size", 28)
		label.add_theme_color_override("font_color", zone.color.darkened(0.38))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		%ZoneNames.add_child(label)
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
	var unlocked: bool = PD.profile.is_level_unlocked(_selected.id, DR.campaign)
	%PlayButton.disabled = not unlocked
	%UnlockLabel.visible = not unlocked
	if not unlocked:
		for previous: CampaignLevelData in _levels:
			if PD.profile.stars.get(previous.id, 0) < 3:
				%UnlockLabel.text = "Сначала пройди «%s» без ошибок." % previous.display_name
				break
	var card: PanelContainer = %LevelCard
	card.position = Vector2(clampf(_selected.map_position.x + 60, 32, 1338),
		clampf(_selected.map_position.y - 180, 125, 575))
	card.show()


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
	for marker: LevelMarker in _markers:
		marker.refresh()
	%Route.configure(DR.campaign)
	if _selected != null and %LevelCard.visible:
		_show_card()


func _on_save_failed(reason: String) -> void:
	%SaveError.text = "Не удалось сохранить прогресс"
	%SaveError.tooltip_text = reason
	%SaveError.show()
