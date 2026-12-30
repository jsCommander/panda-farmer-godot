class_name WorldMap extends BaseLevel

# --- Constants ---

const WORKSHOP: PackedScene = preload("res://components/ui/ui_workshop.tscn")
const FORGE: PackedScene = preload("res://components/ui/ui_forge.tscn")
const DIALOGUE: PackedScene = preload("res://components/ui/dialogue_panel/ui_dialogue_panel.tscn")
const JOURNAL: PackedScene = preload("res://components/ui/ui_quest_log.tscn")

# --- Exports ---

@export var music: AudioStream
@export var shop_scene: PackedScene
@export var codex_scene: PackedScene

# --- @onready ---

@onready var map_canvas: MapCanvas = %MapWorld
@onready var map_ui: MapUI = %UI
@onready var camera: MapCamera = %MapCamera
@onready var ship: ChartShip = %ChartShip
@onready var sea: TextureRect = %Sea
@onready var walk: IslandWalk = %IslandWalk

# --- State ---

var _selected: CampaignLevelData
var _leaving: bool = false
var _sailing: bool = false
var _boarding: bool = false
var _campaign: CampaignData
var _destination: MapIsland
var _moored: MapIsland
var _table_location: Vector2

# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	AM.play_music(music)
	PD.ensure_library()
	SB.level_requested.connect(_on_level_requested)
	SB.player_changed.connect(_on_player_changed)
	SB.shop_requested.connect(_on_map_dialog_requested.bind(shop_scene))
	walk.camp_requested.connect(_on_camp_route)
	SB.loadout_requested.connect(_on_map_dialog_requested.bind(shop_scene, {"tab": 1}))
	map_ui.shop_requested.connect(_on_camp_route)
	map_ui.codex_requested.connect(_on_map_dialog_requested.bind(codex_scene))
	map_ui.level_preview_closed.connect(_clear_selection)
	map_ui.level_play_requested.connect(_on_level_play_requested)
	sea.hide()
	map_canvas.hide()
	map_ui.land.pressed.connect(_on_land_pressed)
	map_ui.quest.pressed.connect(_on_story)
	map_ui.journal.pressed.connect(_on_journal)
	map_ui.compass.destination.connect(walk.navigate)
	walk.position_updated.connect(map_ui.compass.track)
	walk.workshop_requested.connect(_on_workshop_requested)
	walk.rescue_requested.connect(_on_rescue_requested)
	walk.impact.connect(AM.play_ui_sfx.bind(Constants.Sfx.HIT))
	walk.greeting_changed.connect(map_ui.show_greeting)
	map_ui.interact.pressed.connect(walk.interact)
	walk.encounter_requested.connect(_on_encounter_requested)
	walk.ambushed.connect(_on_ambushed)
	walk.boarding_requested.connect(_on_boarding_requested)
	walk.action_changed.connect(map_ui.set_interaction)
	walk.stepped.connect(_on_panda_stepped)
	map_canvas.refresh()
	_restore_island()


func _exit_tree() -> void:
	AM.stop_sfx(Constants.Sfx.FOOTSTEP)
	super._exit_tree()


func _input(event: InputEvent) -> void:
	if _boarding:
		get_viewport().set_input_as_handled()
	elif _sailing and not dialog_manager.is_open and not _leaving:
		if event is InputEventMouseMotion:
			var hovered: MapIsland = map_canvas.island_at(event.position)
			_inspect(hovered if hovered != null else _moored)
		elif (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed) \
				or (event is InputEventScreenTouch and event.pressed):
			var island: MapIsland = map_canvas.island_at(event.position)
			if island != null:
				_voyage(island)


func _unhandled_input(event: InputEvent) -> void:
	if _sailing or _boarding or dialog_manager.is_open or _leaving:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if map_ui.compass.expanded:
			map_ui.compass.expand(false)
		elif map_ui.is_level_preview_visible():
			_clear_selection()
		else:
			walk.tap(event.position)
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		if not map_ui.is_level_preview_visible():
			walk.interact()


func _unhandled_key_input(event: InputEvent) -> void:
	if _leaving or _boarding:
		return
	if event.is_action_pressed("ui_cancel") and not event.is_echo() and not dialog_manager.is_open:
		if map_ui.compass.expanded:
			map_ui.compass.expand(false)
			get_viewport().set_input_as_handled()
			return
		if map_ui.is_level_preview_visible():
			get_viewport().set_input_as_handled()
			_clear_selection()
			return
		if _sailing:
			get_viewport().set_input_as_handled()
			_inspect(_moored)
			_on_land_pressed()
			return
	super._unhandled_key_input(event)

# --- Handlers ---

func _on_camp_route() -> void:
	if _sailing or _boarding or _leaving or dialog_manager.is_open:
		return
	_clear_selection()
	map_ui.compass.expand(false)
	walk.approach_camp()


func _on_workshop_requested(forge: bool) -> void:
	if PD.campaign.rescued(forge) or walk.zone.id != "forest":
		_on_camp_route()
	else:
		walk.approach_encounter(2 if forge else 0)


func _on_journal() -> void:
	if _boarding or _sailing or dialog_manager.is_open or _leaving:
		return
	walk.stop()
	map_ui.compass.expand(false)
	var result: Dictionary = await open_modal(JOURNAL, {"zone": walk.zone})
	if result.has("encounter"):
		if result.encounter in walk.prisoners:
			walk.approach_encounter(result.encounter)
		else:
			walk.visit(result.encounter)
	elif result.has("port"):
		walk.go_to_port()
	elif result.has("story"):
		_on_story()


func _on_rescue_requested(index: int) -> void:
	var trainer: bool = walk.zone.levels[index].id == CampaignData.TRAINER_GUARD
	var smith: bool = index == 2
	var captive: IslandWalk.Prisoner = walk.prisoners[index]
	var speaker: String = "Кузнец" if smith else "Торговец"
	var thanks: String = "Спасибо! Они заставляли меня ковать замки для этих клеток." if smith else \
		"Свобода! Я вёз доски к причалу, когда эти разбойники заперли меня здесь."
	var invitation: String = "Иду на корабль! После ремонта загляни в кузницу с рецептами." if smith else \
		"Отнесу доски капитану. Помоги ему заделать пробоину и приходи в мою лавку за свитками!"
	if smith and PD.campaign.has_cabin(CampaignData.Cabin.FORGE):
		invitation = "Иду на корабль! Приноси рецепты в кузницу за правой дверью."
	elif not smith and PD.campaign.has_cabin(CampaignData.Cabin.SHOP):
		invitation = "Иду на корабль! Заходи за рецептами в лавку за левой дверью."
	if trainer:
		speaker = "Тренер Сова"
		thanks = "Ух! Роботы приняли меня за игрушку. Хорошо, что Росток-лекарь успел спрятаться."
		invitation = "Лечу на корабль! Найди меня там, и сможешь взять Ростка-лекаря с собой."
	var lines: Array[DialoguePanel.Line] = [
		DialoguePanel.Line.new(speaker, thanks, captive.actor.texture),
		DialoguePanel.Line.new("Панда", "У причала стоит наш корабль. Пойдёшь к нам в команду?"),
		DialoguePanel.Line.new(speaker, invitation, captive.actor.texture),
	]
	walk.stop()
	map_ui.set_cinematic_active(true)
	AM.play_ui_sfx(Constants.Sfx.CONFIRM)
	captive.release()
	await open_modal(DIALOGUE, {"lines": lines})
	if trainer:
		SB.trainer_rescue_requested.emit()
	else:
		SB.rescue_requested.emit(smith)
	if (PD.campaign.trainer_rescued if trainer else PD.campaign.rescued(smith)):
		walk.send_aboard(index)
	else:
		captive.actor.position = Vector3.ZERO
		captive.gate.show()
	map_ui.set_navigation(walk.zone, false)
	map_ui.set_cinematic_active(false)


func _on_land_pressed() -> void:
	if not _sailing or _boarding or _destination != _moored:
		return
	if _moored.zone == walk.zone:
		_set_sailing(false)
		_on_map_dialog_requested(shop_scene, {"location": _table_location})
	else:
		_enter(_moored.zone, _moored.zone.levels[0], true)


func _on_boarding_requested() -> void:
	if _sailing or _boarding or _leaving or dialog_manager.is_open or walk.location.distance_to(IslandScenery.PORT) >= IslandWalk.REACH:
		return
	_on_map_dialog_requested(shop_scene)


func _open_chart() -> void:
	_boarding = true
	map_ui.set_cinematic_active(true)
	_set_sailing(true)
	_moored = map_canvas.island_for_zone(walk.zone.id)
	ship.position = map_canvas.harbor(_moored)
	ship.hide()
	await map_canvas.unfold()
	ship.visible = PD.campaign.has_chart()
	for id: String in PD.campaign.pending_zone_reveal_ids.duplicate():
		var island: MapIsland = map_canvas.island_for_zone(id)
		await island.reveal()
		SB.zone_reveal_completed.emit(id)
	_boarding = false
	map_ui.set_cinematic_active(false)
	map_ui.set_navigation(walk.zone, true)
	_inspect(_moored)


func _voyage(island: MapIsland) -> void:
	_inspect(island)
	if island == _moored or not PD.campaign.can_sail() or not PD.campaign.is_zone_available(island.zone):
		return
	_boarding = true
	map_ui.set_cinematic_active(true)
	AM.play_ui_sfx(Constants.Sfx.CONFIRM)
	await ship.sail(map_canvas.course(_moored, island))
	_moored = island
	_boarding = false
	map_ui.set_cinematic_active(false)
	AM.play_ui_sfx(Constants.Sfx.LANDING)
	_inspect(island)


func _on_story() -> void:
	if _boarding or _sailing or dialog_manager.is_open:
		return
	var zone: ZoneData = walk.zone
	var lines: Array[DialoguePanel.Line] = []
	if PD.campaign.is_zone_completed(zone):
		lines.append(DialoguePanel.Line.new(zone.guide_name, zone.ending, zone.guide))
		var index: int = PD.campaign.zones.find(zone)
		if index >= 0:
			var destination: ZoneData = PD.campaign.zones[index + 1] if index + 1 < PD.campaign.zones.size() else PD.campaign.library_zone
			if destination != null and destination.id in PD.campaign.pending_zone_reveal_ids:
				lines.append(DialoguePanel.Line.new("Панда", "Нашёл фрагмент карты! Здесь отмечен остров «%s». Разложу карту на столе на палубе." % destination.display_name))
	else:
		lines.append(DialoguePanel.Line.new(zone.guide_name, zone.opening, zone.guide))
		var request: String = zone.request
		var question: String = "Я помогу! Где их искать?"
		if zone.id == "forest":
			if not PD.campaign.merchant_rescued and PD.campaign.ship_level == 0:
				question = "Помогу! Только наш корабль разбит. Где бы достать доски?"
			if PD.campaign.merchant_rescued or PD.campaign.smith_rescued:
				request = "Стражи стерегут ключи от северных ворот."
				if not PD.campaign.smith_rescued:
					request += " Кузнец в клетке на восточном утёсе."
				if not PD.campaign.merchant_rescued:
					request += " Торговец с досками в западной чаще."
		elif zone.id == "robots" and PD.campaign.trainer_rescued:
			request = "Сова уже в безопасности. Теперь останови начальника фабрики на севере."
		lines.append(DialoguePanel.Line.new("Панда", question))
		lines.append(DialoguePanel.Line.new(zone.guide_name, request, zone.guide))
		var boss: String = zone.levels.back().opponent(0).display_name.get_slice(" · ", 0)
		var keys: int = PD.campaign.defeated_lieutenants(zone)
		var hint: String = "Ворота открыты! На севере тебя ждёт %s." % boss
		if keys < CampaignData.LIEUTENANTS:
			hint = "За северными воротами — %s. За каждое задание получишь ключ. Ищи стражей на компасе. Ключей у тебя: %d из %d." % [boss, keys, CampaignData.LIEUTENANTS]
		lines.append(DialoguePanel.Line.new(zone.guide_name, hint, zone.guide))
	map_ui.compass.expand(false)
	map_ui.set_cinematic_active(true)
	walk.meet_guide()
	await _on_map_dialog_requested(DIALOGUE, {"lines": lines})
	walk.guide.hide()
	map_ui.set_cinematic_active(false)


func _on_ambushed(level: CampaignLevelData) -> void:
	_selected = level
	_on_level_requested(level.id)


func _on_level_play_requested(id: String) -> void:
	if _selected != null and _selected.id == id:
		SB.level_requested.emit(id)


func _on_player_changed() -> void:
	if not is_inside_tree():
		return
	if dialog_manager.current_dialog is DevConsoleDialog:
		if walk.zone.id not in PD.campaign.visited_zone_ids:
			return
		if _campaign.dev_coordinates != PD.campaign.dev_coordinates:
			_campaign = PD.campaign
			map_canvas.refresh()
			if _sailing and _moored != null:
				ship.visible = PD.campaign.has_chart()
				_inspect(_moored)
			return
	_refresh_companion()
	if map_canvas.refresh() or _campaign != PD.campaign or not PD.campaign.is_zone_available(walk.zone):
		_restore_island()


func _on_map_dialog_requested(scene: PackedScene, data: Dictionary = {}) -> void:
	if _boarding or _leaving or _quitting or dialog_manager.is_open:
		return
	_clear_selection()
	camera.cancel_input()
	walk.stop()
	var result: Dictionary = await open_modal(scene, data)
	while result.has("workshop") and not _quitting:
		var smith: bool = result.workshop == PandaCamp.Station.SMITH
		if PD.campaign.aboard(smith):
			var room: Dictionary = await open_modal(FORGE if smith else WORKSHOP, {"zone": walk.zone})
			while room.has("equipment") and not _quitting:
				await open_modal(shop_scene, room)
				if not _quitting:
					room = await open_modal(FORGE, {"location": room.location})
		if _quitting:
			return
		result = await open_modal(shop_scene, {"location": result.location})
	if scene == shop_scene and not _quitting:
		walk.scenery.refresh_ship(PD.campaign)
		map_ui.set_navigation(walk.zone, false)
		if result.get("sail", false):
			_table_location = result.location
			_open_chart()


func _on_encounter_requested(level: CampaignLevelData) -> void:
	if _leaving or dialog_manager.is_open or PD.campaign.level_state(level.id) >= Constants.LevelState.COMPLETED:
		return
	if PD.campaign.is_level_unlocked(level.id):
		PD.select_level(level.id)
	walk.set_process(false)
	_selected = level
	map_ui.show_level_preview(level)
	AM.play_ui_sfx(Constants.Sfx.MENU_OPEN)


func _on_panda_stepped() -> void:
	AM.play_movement_sfx(Constants.Sfx.FOOTSTEP)


func _on_level_requested(id: String) -> void:
	if _leaving or dialog_manager.is_open or _selected == null or _selected.id != id:
		return
	if not PD.select_level(id):
		return
	_leaving = true
	_clear_selection()
	open_battle()

# --- Public ---

func open_modal(scene: PackedScene, data: Dictionary = {}) -> Dictionary:
	if _boarding:
		return {}
	return await super.open_modal(scene, data)

# --- Private ---

func _restore_island() -> void:
	var level: CampaignLevelData = PD.campaign.level_by_id(PD.campaign.last_level_id)
	if level == null or not PD.campaign.is_level_unlocked(level.id):
		level = map_canvas.points[0].level
	_enter(PD.campaign.zone_for_level(level.id), level, false)


func _enter(zone: ZoneData, level: CampaignLevelData, landed: bool) -> void:
	_campaign = PD.campaign
	var arriving: bool = zone.id not in _campaign.visited_zone_ids
	var island: MapIsland = map_canvas.island_for_zone(zone.id)
	var at_pier: bool = landed or arriving or _campaign.first_landing or (zone.id == "forest" and PD.selected_level_id.is_empty() \
		and level == zone.levels[0] and not _campaign.guard_defeated(false))
	walk.enter(island, PD.campaign, level, at_pier)
	var boss: CampaignLevelData = zone.levels.back()
	map_ui.compass.configure(walk.scenery.grid, walk.camera_rig.rotation.y, walk.points, zone, _campaign)
	_set_sailing(false)
	_refresh_companion()
	if _campaign.first_landing:
		_boarding = true
		map_ui.set_cinematic_active(true)
		_begin_journey.call_deferred(level)
		return
	PD.visit_level(level.id)
	if arriving or (level == boss and _campaign.is_zone_completed(zone) and PD.selected_level_id == boss.id):
		_on_story.call_deferred()
	Log.log_info("WorldMap", "Island: " + zone.id)


func _begin_journey(level: CampaignLevelData) -> void:
	if _quitting or not PD.campaign.first_landing:
		return
	if PlayerData.TWIG.id not in PD.campaign.owned_item_ids and not PD.player.is_skill_equipped("mage_fireball") \
			and not PD.player.is_skill_equipped("common_heal"):
		await walk.shipwreck()
	_boarding = false
	map_ui.set_cinematic_active(false)
	await _on_map_dialog_requested(shop_scene)
	if not _quitting and not PD.campaign.first_landing:
		PD.visit_level(level.id)
		_on_story.call_deferred()


func _set_sailing(value: bool) -> void:
	_destination = null
	_sailing = value
	camera.cancel_input()
	sea.visible = value
	map_canvas.visible = value
	walk.visible = not value
	map_ui.set_navigation(walk.zone, value)
	_clear_selection()
	if _boarding:
		map_ui.set_cinematic_active(true)


func _inspect(island: MapIsland) -> void:
	_destination = island
	map_ui.inspect_island(island.zone, island == _moored)
	map_ui.land.text = "На палубу" if _moored.zone == walk.zone else "Высадиться"


func _clear_selection() -> void:
	_selected = null
	if map_ui.is_level_preview_visible():
		AM.play_ui_sfx(Constants.Sfx.MENU_CLOSE)
		map_ui.hide_level_preview()
	walk.set_process(not _leaving and not _sailing)


func _refresh_companion() -> void:
	var slot: SkillSlotData = PD.player.skill_slot("pet")
	var pet: PetData = slot.skill.pet if slot != null and slot.skill != null else null
	walk.walker.set_companion(pet)
