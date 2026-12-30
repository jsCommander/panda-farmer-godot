class_name WorldMap extends BaseLevel

# --- Constants ---

const WORKSHOP: PackedScene = preload("res://components/ui/ui_workshop.tscn")
const FORGE: PackedScene = preload("res://components/ui/ui_forge.tscn")
const DIALOGUE: PackedScene = preload("res://components/ui/dialogue_panel/ui_dialogue_panel.tscn")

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
	map_ui.compass.destination.connect(walk.navigate)
	walk.position_updated.connect(map_ui.compass.track)
	walk.workshop_requested.connect(_on_workshop_requested)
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
	if PD.campaign.aboard(forge):
		_on_camp_route()
		return
	if not walk.scenery.artisan_visible(forge):
		walk.visit(2 if forge else 0)
		return
	_on_map_dialog_requested(FORGE if forge else WORKSHOP, {"zone": walk.zone})


func _on_land_pressed() -> void:
	if not _sailing or _boarding or _destination != _moored:
		return
	if _moored.zone == walk.zone:
		_set_sailing(false)
	else:
		_enter(_moored.zone, _moored.zone.levels[0], true)


func _on_boarding_requested() -> void:
	if _sailing or _boarding or _leaving or dialog_manager.is_open or walk.location.distance_to(IslandScenery.PORT) >= IslandWalk.REACH:
		return
	_on_map_dialog_requested(shop_scene)


func _open_chart() -> void:
	if PD.campaign.ship_level == 0 or PD.campaign.first_landing:
		return
	_boarding = true
	map_ui.set_cinematic_active(true)
	await walk.board()
	_set_sailing(true)
	_moored = map_canvas.island_for_zone(walk.zone.id)
	ship.position = map_canvas.harbor(_moored)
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
	if island == _moored or not PD.campaign.is_zone_available(island.zone):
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
			if destination != null:
				var chart: MapIsland = map_canvas.island_for_zone(destination.id)
				lines.append(DialoguePanel.Line.new("Панда", "У босса была карта! Координаты: %s. Корабль ждёт у причала." % chart.chart_title()))
	else:
		lines.append(DialoguePanel.Line.new(zone.guide_name, zone.opening, zone.guide))
		lines.append(DialoguePanel.Line.new("Панда", "Я помогу! Где их искать?"))
		lines.append(DialoguePanel.Line.new(zone.guide_name, zone.request, zone.guide))
	map_ui.compass.expand(false)
	map_ui.set_cinematic_active(true)
	var guide_head: Vector2 = walk.meet_guide()
	await _on_map_dialog_requested(DIALOGUE, {"lines": lines, "guide_head": guide_head, "panda_head": walk.panda_head()})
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
		await open_modal(FORGE if smith else WORKSHOP, {"zone": walk.zone})
		result = await open_modal(shop_scene, {"location": result.location})
	if scene == shop_scene and not _quitting:
		walk.scenery.refresh_ship(PD.campaign)
		map_ui.set_navigation(walk.zone, false)
		if result.get("sail", false):
			_open_chart()


func _on_encounter_requested(level: CampaignLevelData) -> void:
	if _leaving or dialog_manager.is_open:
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
	walk.enter(island, PD.campaign, level, landed or _campaign.first_landing)
	var boss: CampaignLevelData = zone.levels.back()
	map_ui.compass.configure(walk.scenery.grid, walk.camera_rig.rotation.y, walk.points, zone, _campaign)
	_set_sailing(false)
	_refresh_companion()
	if _campaign.first_landing:
		_begin_journey.call_deferred(level)
		return
	PD.visit_level(level.id)
	if arriving or (level == boss and _campaign.is_zone_completed(zone) and not _campaign.pending_zone_reveal_ids.is_empty()):
		_on_story.call_deferred()
	Log.log_info("WorldMap", "Island: " + zone.id)


func _begin_journey(level: CampaignLevelData) -> void:
	if _quitting or not PD.campaign.first_landing:
		return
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
