class_name MapUI extends LevelUI

# --- Signals ---

signal shop_requested
signal codex_requested
signal level_preview_closed
signal level_play_requested(level_id: String)
signal zoom_requested(direction: int)

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var panda_status: PandaStatus = %PandaStatus
@onready var shop_button: Button = %ShopButton
@onready var codex_button: Button = %CodexButton
@onready var save_error_plate: Backplate = %SaveErrorPlate
@onready var save_error: Label = %SaveError
@onready var preview_layout: CenterContainer = %PreviewLayout
@onready var panda_slot: Control = %PandaSlot
@onready var level_card: MapLevelCard = %LevelPreview
@onready var zoom_controls: HBoxContainer = %ZoomControls
@onready var zoom_out_button: Button = %ZoomOutButton
@onready var zoom_in_button: Button = %ZoomInButton
@onready var navigation: Control = %Navigation
@onready var chart: TextureRect = %Chart
@onready var island_name: Label = %IslandName
@onready var objectives: Label = %Objectives
@onready var guide: TextureRect = %Guide
@onready var land: Button = %Land
@onready var compass: IslandCompass = %Compass
@onready var speech: TextureRect = %Speech
@onready var line: Label = %Line
@onready var interact: Button = %Interact
@onready var quest: Button = %Quest

# --- State ---

var panda_data: PandaStatusData = PandaStatusData.new()

# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	shop_button.pressed.connect(shop_requested.emit)
	compass.expanded_changed.connect(_on_compass_expanded)
	codex_button.pressed.connect(codex_requested.emit)
	zoom_out_button.pressed.connect(func() -> void: zoom_requested.emit(-1))
	zoom_in_button.pressed.connect(func() -> void: zoom_requested.emit(1))
	panda_status.data = panda_data
	SB.player_changed.connect(_on_player_changed)
	SB.save_failed.connect(_on_save_failed)
	save_error_plate.hide()
	level_card.close_requested.connect(level_preview_closed.emit)
	level_card.play_requested.connect(level_play_requested.emit)
	_refresh_player()


# --- Handlers ---

func _on_compass_expanded(expanded: bool) -> void:
	interact.visible = not expanded and compass.visible and not interact.text.is_empty()
	quest.visible = expanded and compass.visible
	panda_status.visible = quest.visible
	if expanded:
		speech.hide()


func _on_player_changed() -> void:
	_refresh_player()


func _on_save_failed(reason: String) -> void:
	save_error.text = "Не удалось сохранить прогресс"
	save_error.accessibility_description = reason
	save_error_plate.show()

# --- Public ---

func set_cinematic_active(active: bool) -> void:
	navigation.visible = not active
	actions.visible = not active
	panda_status.visible = not active and quest.visible
	zoom_controls.hide()
	if active:
		get_viewport().gui_release_focus()


func set_zoom_availability(can_zoom_out: bool, can_zoom_in: bool) -> void:
	zoom_out_button.disabled = not can_zoom_out
	zoom_in_button.disabled = not can_zoom_in


func is_level_preview_visible() -> bool:
	return preview_layout.visible


func show_level_preview(level: CampaignLevelData) -> void:
	navigation.hide()
	level_card.show_level(level)
	preview_layout.show()


func show_zone_gate(zone: ZoneData) -> void:
	navigation.hide()
	level_card.show_zone_gate(zone)
	preview_layout.show()


func hide_level_preview() -> void:
	navigation.show()
	preview_layout.hide()
	level_card.clear()


func contains_pointer(point: Vector2) -> bool:
	if _contains_pointer(chart, point):
		return true
	if super.contains_pointer(point):
		return true
	return _contains_pointer(panda_status, point) or _contains_pointer(save_error_plate, point) \
		or _contains_pointer(level_card, point) or _contains_pointer(zoom_controls, point)


func set_navigation(zone: ZoneData, sailing: bool) -> void:
	shop_button.visible = not sailing
	zoom_controls.hide()
	chart.visible = sailing
	compass.visible = not sailing
	_on_compass_expanded(compass.expanded)
	speech.hide()
	compass.accessibility_name = zone.display_name
	var defeated: int = PD.campaign.defeated_lieutenants(zone)
	quest.text = "Подручные %d/3" % defeated
	if PD.campaign.ship_level == 0:
		quest.text = "К капитану" if PD.campaign.level_state("forest_nouns") >= Constants.LevelState.COMPLETED else "Починить корабль"
	elif PD.campaign.is_zone_completed(zone):
		quest.text = "Корабль ждёт"
	elif defeated == CampaignData.LIEUTENANTS:
		quest.text = "Босс на севере"


func inspect_island(zone: ZoneData, moored: bool) -> void:
	var area: ZoneData = zone if zone != null else CampaignData.LIBRARY_TEMPLATE
	island_name.text = area.display_name
	guide.texture = area.guide
	land.visible = moored
	if zone == null:
		objectives.text = "Добудь координаты у босса Бездны."
	elif not PD.campaign.is_zone_available(zone):
		var previous: ZoneData = PD.campaign.zones[PD.campaign.zones.find(zone) - 1]
		objectives.text = "Забери координаты у босса на острове «%s»." % previous.display_name \
			if PD.campaign.has_zone_lessons(zone) else "Заданий на выбранном языке пока нет."
	else:
		var tasks: PackedStringArray = []
		if not PD.campaign.is_zone_completed(zone):
			var places: Array[String] = ["у лавки", "в роще", "за кузницей"]
			var remaining: PackedStringArray = []
			for i: int in CampaignData.LIEUTENANTS:
				if PD.campaign.level_state(zone.levels[i].id) < Constants.LevelState.COMPLETED:
					remaining.append(places[i])
			if not remaining.is_empty():
				tasks.append("Подручные (%d): %s" % [remaining.size(), ", ".join(remaining)])
			tasks.append("Босс: " + zone.levels.back().opponent(0).display_name.get_slice(" · ", 0))
		else:
			tasks.append("Босс побеждён")
		var patrols: int = 0
		for patrol: CampaignLevelData in zone.levels.slice(CampaignData.LIEUTENANTS, -1):
			if PD.campaign.level_state(patrol.id) < Constants.LevelState.COMPLETED:
				patrols += 1
		if patrols > 0:
			tasks.append("Патрулей на тропах: %d" % patrols)
		objectives.text = "\n".join(tasks)


func show_greeting(text: String, head: Vector2) -> void:
	line.text = text
	speech.visible = not text.is_empty() and not compass.expanded and navigation.get_rect().has_point(head)
	if speech.visible:
		speech.position = (head - Vector2(speech.size.x * 0.2, speech.size.y)).clamp(Vector2.ZERO, navigation.size - speech.size)


func set_interaction(title: String, _at_port: bool) -> void:
	interact.text = title
	_on_compass_expanded(compass.expanded)

# --- Private ---

func _refresh_player() -> void:
	panda_data.money = PD.player.money
	var stats: CharacterData = PD.effective_stats
	panda_data.max_health = stats.value("max_health")
	panda_data.health = panda_data.max_health
	panda_data.attack = stats.value("strength")
	panda_data.magic = stats.value("magic")
	panda_data.defense = stats.value("physical_defense")
	panda_data.magic_defense = stats.value("magic_defense")
