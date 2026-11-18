extends BaseLevel

# --- Constants ---

const SHOP: PackedScene = preload("res://components/ui/dialog_shop/dialog_shop.tscn")
const LOADOUT: PackedScene = preload("res://components/ui/dialog_loadout/dialog_loadout.tscn")
const CODEX: PackedScene = preload("res://components/ui/dialog_codex/dialog_codex.tscn")

# --- @onready ---

@onready var map_canvas: MapCanvas = %MapWorld
@onready var map_ui: MapUI = %UI
@onready var camera: MapCamera = %MapCamera
@onready var panda_anchor: MapPanda = %PandaAnchor

# --- State ---

var _markers: Array[LevelMarker] = []
var _markers_by_id: Dictionary[String, LevelMarker] = {}
var _levels: Array[CampaignLevelData] = []
var _selected: CampaignLevelData
var _at_level: String = ""
var _travelling: bool = false
var _leaving: bool = false

# --- Lifecycle ---


func _ready() -> void:
	super._ready()
	AM.play_map_music()
	SB.level_requested.connect(_on_level_requested)
	SB.profile_changed.connect(_on_profile_changed)
	SB.shop_requested.connect(_on_map_dialog_requested.bind(SHOP))
	SB.loadout_requested.connect(_on_map_dialog_requested.bind(LOADOUT))
	map_ui.shop_requested.connect(SB.shop_requested.emit)
	map_ui.codex_requested.connect(_on_map_dialog_requested.bind(CODEX))
	map_ui.level_preview_closed.connect(_on_selection_dismissed)
	map_ui.level_play_requested.connect(_on_level_play_requested)
	camera.tapped.connect(_on_map_tapped)
	camera.browsing_started.connect(_on_selection_dismissed)
	_levels = DR.campaign.all_levels()
	if not _bind_markers():
		return
	var current: CampaignLevelData = DR.level_by_id(PD.profile.last_level)
	if current == null or not PD.profile.is_level_unlocked(current.id, DR.campaign):
		current = _levels[0]
	_at_level = current.id
	panda_anchor.place(_marker_position(current.id))
	_refresh()
	camera.snap_to_target()


func _input(event: InputEvent) -> void:
	if dialog_manager.is_open or _leaving:
		camera.cancel_pointer()
		return
	if event is InputEventMouseButton or event is InputEventMouseMotion or event is InputEventPanGesture:
		if not camera.pointer_down and map_ui.contains_pointer(event.position):
			return
		camera.handle_input(event)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo() and map_ui.is_level_preview_visible() and not dialog_manager.is_open:
		get_viewport().set_input_as_handled()
		_clear_selection()
		return
	super._unhandled_key_input(event)


# --- Handlers ---

func _on_selection_dismissed() -> void:
	_clear_selection()


func _on_level_play_requested(id: String) -> void:
	if _travelling or _selected == null or _selected.id != id or dialog_manager.is_open or _leaving:
		return
	SB.level_requested.emit(id)


func _on_profile_changed() -> void:
	if is_inside_tree():
		_refresh()


func _on_map_dialog_requested(scene: PackedScene) -> void:
	if _leaving or dialog_manager.is_open:
		return
	_clear_selection()
	camera.cancel_pointer()
	await open_modal(scene)



func _on_map_tapped(point: Vector2) -> void:
	for marker: LevelMarker in _markers:
		if marker.is_visible_in_tree() and marker._has_point(marker.get_global_transform().affine_inverse() * point):
			_on_level_selected(marker.level.id)
			return
	for child: Node in map_canvas.get_children():
		if child is MapIsland and not PD.profile.is_zone_unlocked(DR.campaign.zones.find(child.zone), DR.campaign):
			if child.get_global_rect().has_point(point):
				_show_zone_gate(child.zone)
				return
	_clear_selection()


func _on_level_selected(id: String) -> void:
	if _leaving or dialog_manager.is_open:
		return
	var destination: CampaignLevelData = DR.level_by_id(id)
	if destination == null:
		return
	_clear_selection()
	var zone: ZoneData = DR.zone_for_level(id)
	if not PD.profile.is_zone_unlocked(DR.campaign.zones.find(zone), DR.campaign):
		_show_zone_gate(zone)
		return
	_selected = destination
	for marker: LevelMarker in _markers:
		marker.set_selected(marker.level == destination)
	# Locked lessons can explain their prerequisite, but never move the panda.
	if not PD.profile.is_level_unlocked(id, DR.campaign):
		_show_card()
		return
	var points: Array[Vector2] = []
	if _travelling:
		# Rejoin the route at the nearest location when the destination changes mid-trip.
		var nearest: float = INF
		for level: CampaignLevelData in _levels:
			if not PD.profile.is_level_unlocked(level.id, DR.campaign):
				continue
			var distance: float = panda_anchor.position.distance_squared_to(_marker_position(level.id))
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
	camera.cancel_pointer()
	camera.arrive_to_point(_marker_position(id) + camera.follow_target_offset)
	_travelling = true
	panda_anchor.travel(points, func() -> void:
		_at_level = id
		_travelling = false
		AM.play_ui_sfx(Constants.Sfx.EQUIP)
		if _selected == destination:
			_show_card())


func _on_level_requested(id: String) -> void:
	if _leaving or _travelling or dialog_manager.is_open or not PD.select_level(id):
		return
	_leaving = true
	_clear_selection()
	get_tree().change_scene_to_file.call_deferred(Constants.BATTLE_SCENE)

# --- Private ---

func _bind_markers() -> bool:
	var islands: Dictionary[String, MapIsland] = {}
	for child: Node in map_canvas.get_children():
		if child is not MapIsland:
			continue
		var island: MapIsland = child
		if island.zone == null or DR.zone_by_id(island.zone.id) != island.zone:
			Log.log_error(name, "Map island must reference a zone from the campaign: %s" % island.name)
			return false
		if islands.has(island.zone.id):
			Log.log_error(name, "Duplicate map island: %s" % island.zone.id)
			return false
		islands[island.zone.id] = island
		for marker: LevelMarker in island.markers():
			if marker.level == null or not island.zone.levels.has(marker.level):
				Log.log_error(name, "Map marker must reference a level from its island's zone: %s" % marker.name)
				return false
			if _markers_by_id.has(marker.level.id):
				Log.log_error(name, "Duplicate map marker: %s" % marker.level.id)
				return false
			_markers_by_id[marker.level.id] = marker
	for zone: ZoneData in DR.campaign.zones:
		if not islands.has(zone.id):
			Log.log_error(name, "Missing authored map island: %s" % zone.id)
			return false
	for level: CampaignLevelData in _levels:
		if not _markers_by_id.has(level.id):
			Log.log_error(name, "Missing authored map marker: %s" % level.id)
			return false
		var marker: LevelMarker = _markers_by_id[level.id]
		marker.level_selected.connect(_on_level_selected)
		_markers.append(marker)
	return true


func _marker_position(id: String) -> Vector2:
	return _markers_by_id[id].center_in(map_canvas)


func _show_card() -> void:
	if _selected == null or _leaving or dialog_manager.is_open:
		return
	var zone: ZoneData = DR.zone_for_level(_selected.id)
	if not PD.profile.is_zone_unlocked(DR.campaign.zones.find(zone), DR.campaign):
		_show_zone_gate(zone)
		return
	map_ui.show_level_preview(_selected)


func _show_zone_gate(zone: ZoneData) -> void:
	if _leaving or dialog_manager.is_open:
		return
	_clear_selection()
	map_ui.show_zone_gate(zone)


func _clear_selection() -> void:
	_selected = null
	map_ui.hide_level_preview()
	for marker: LevelMarker in _markers:
		marker.set_selected(false)


func _refresh() -> void:
	for child: Node in map_canvas.get_children():
		if child is MapIsland:
			child.refresh()
	for marker: LevelMarker in _markers:
		marker.refresh()
