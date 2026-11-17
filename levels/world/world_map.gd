extends BaseLevel

const SHOP: PackedScene = preload("res://components/ui/dialog_shop/dialog_shop.tscn")
const LOADOUT: PackedScene = preload("res://components/ui/dialog_loadout/dialog_loadout.tscn")

var _markers: Array[LevelMarker] = []
var _markers_by_id: Dictionary[String, LevelMarker] = {}
var _levels: Array[CampaignLevelData] = []
var _selected: CampaignLevelData
var _at_level: String = ""
var _travelling: bool = false
var _leaving: bool = false

@onready var map_canvas: Control = %MapCanvas


func _ready() -> void:
	super._ready()
	AM.play_map_music()
	SB.level_requested.connect(_on_level_requested)
	SB.profile_changed.connect(_refresh)
	SB.save_failed.connect(_on_save_failed)
	SB.shop_requested.connect(_open_map_dialog.bind(SHOP))
	SB.loadout_requested.connect(_open_map_dialog.bind(LOADOUT))
	%ShopButton.pressed.connect(SB.shop_requested.emit)
	%SkillsButton.pressed.connect(SB.loadout_requested.emit)
	%CloseButton.pressed.connect(_close_card)
	%PlayButton.pressed.connect(_play)
	%LevelCard.resized.connect(_position_card)
	%LevelCard.minimum_size_changed.connect(_resize_card)
	map_canvas.resized.connect(_position_card)
	map_canvas.gui_input.connect(_on_map_input)
	%WalletPanel.minimum_size_changed.connect(%WalletPanel.reset_size)
	%LevelCard.hide()
	%SaveError.hide()
	_levels = DR.campaign.all_levels()
	if not _bind_markers():
		return
	var current: CampaignLevelData = DR.level_by_id(PD.profile.last_level)
	if current == null:
		current = _levels[0]
	_at_level = current.id
	%PandaAnchor.place(_marker_position(current.id))
	_refresh()


func _bind_markers() -> bool:
	var islands: Dictionary[String, MapIsland] = {}
	for child: Node in map_canvas.get_children():
		if child is not MapIsland:
			continue
		var island: MapIsland = child
		if island.zone == null or DR.zone_by_id(island.zone.id) != island.zone:
			push_error("Map island must reference a zone from the campaign: %s" % island.name)
			return false
		if islands.has(island.zone.id):
			push_error("Duplicate map island: %s" % island.zone.id)
			return false
		islands[island.zone.id] = island
		for marker: LevelMarker in island.markers():
			if marker.level == null or not island.zone.levels.has(marker.level):
				push_error("Map marker must reference a level from its island's zone: %s" % marker.name)
				return false
			if _markers_by_id.has(marker.level.id):
				push_error("Duplicate map marker: %s" % marker.level.id)
				return false
			_markers_by_id[marker.level.id] = marker
	for zone: ZoneData in DR.campaign.zones:
		if not islands.has(zone.id):
			push_error("Missing authored map island: %s" % zone.id)
			return false
	for level: CampaignLevelData in _levels:
		if not _markers_by_id.has(level.id):
			push_error("Missing authored map marker: %s" % level.id)
			return false
		var marker: LevelMarker = _markers_by_id[level.id]
		marker.level_selected.connect(_on_level_selected)
		_markers.append(marker)
	return true


func _marker_position(id: String) -> Vector2:
	return _markers_by_id[id].center_in(map_canvas)


func _on_map_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_close_card()


func _on_level_selected(id: String) -> void:
	if dialog_manager.is_open:
		return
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
			var distance: float = %PandaAnchor.position.distance_squared_to(_marker_position(level.id))
			if distance < nearest:
				nearest = distance
				_at_level = level.id
		points.append(_marker_position(_at_level))
	var from: int = _levels.find(DR.level_by_id(_at_level))
	var to: int = _levels.find(destination)
	var step: int = 1 if to > from else -1
	if from != to:
		for index: int in range(from + step, to + step, step):
			points.append(_marker_position(_levels[index].id))
	else:
		points.append(_marker_position(destination.id))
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
	var point: Vector2 = _marker_position(_selected.id)
	var desired_x: float = point.x + 84.0
	if desired_x + card.size.x > map_canvas.size.x - 32.0:
		desired_x = point.x - 84.0 - card.size.x
	card.position = Vector2(clampf(desired_x, 32.0, maxf(32.0, map_canvas.size.x - card.size.x - 32.0)),
		clampf(point.y - card.size.y * 0.5, 144.0,
			maxf(144.0, map_canvas.size.y - card.size.y - 32.0)))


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
	for marker: LevelMarker in _markers:
		marker.refresh()
	if _selected != null and %LevelCard.visible:
		_show_card()


func _on_save_failed(reason: String) -> void:
	%SaveError.text = "Не удалось сохранить прогресс"
	%SaveError.tooltip_text = reason
	%SaveError.show()


func _on_level_requested(id: String) -> void:
	if _leaving or dialog_manager.is_open or not PD.select_level(id):
		return
	_leaving = true
	get_tree().change_scene_to_file.call_deferred(Constants.BATTLE_SCENE)


func _open_map_dialog(scene: PackedScene) -> void:
	if _leaving or dialog_manager.is_open:
		return
	_close_card()
	await open_modal(scene)
