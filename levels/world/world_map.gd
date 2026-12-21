class_name WorldMap extends BaseLevel

# --- Constants ---

const SHOP: String = "res://components/ui/dialog_shop/ui_dialog_shop.tscn"
const LOADOUT: String = "res://components/ui/dialog_loadout/ui_dialog_loadout.tscn"
const CODEX: String = "res://components/ui/dialog_codex/ui_dialog_codex.tscn"
const BATTLE_LOADING: String = "res://components/ui/dialog_battle_loading/ui_dialog_battle_loading.tscn"

# --- @onready ---

@onready var map_canvas: MapCanvas = %MapWorld
@onready var map_ui: MapUI = %UI
@onready var camera: MapCamera = %MapCamera
@onready var panda_anchor: MapPanda = %PandaAnchor

# --- State ---

var _points: Array[MapPointData] = []
var _route_points: Array[Vector2] = []
var _point_route_indices: Array[int] = []
var _route_indices: Array[int] = []
var _selected: CampaignLevelData
var _at_index: int = 0
var _travelling: bool = false
var _leaving: bool = false
var _revealing_island: bool = false

# --- Lifecycle ---


func _ready() -> void:
	super._ready()
	AM.play_map_music()
	PD.ensure_library()
	SB.level_requested.connect(_on_level_requested)
	SB.zone_reveal_requested.connect(_on_zone_reveal_requested)
	SB.player_changed.connect(_on_player_changed)
	SB.shop_requested.connect(_on_map_dialog_requested.bind(SHOP))
	SB.loadout_requested.connect(_on_map_dialog_requested.bind(LOADOUT))
	map_ui.shop_requested.connect(SB.shop_requested.emit)
	map_ui.codex_requested.connect(_on_map_dialog_requested.bind(CODEX))
	map_ui.level_preview_closed.connect(_on_selection_dismissed)
	map_ui.level_play_requested.connect(_on_level_play_requested)
	map_ui.zoom_requested.connect(camera.step_zoom)
	camera.tapped.connect(_on_map_tapped)
	camera.browsing_started.connect(_on_selection_dismissed)
	camera.zoom_availability_changed.connect(map_ui.set_zoom_availability)
	map_canvas.level_selected.connect(_on_level_selected)
	panda_anchor.arrived.connect(_on_panda_arrived)
	panda_anchor.stepped.connect(_on_panda_stepped)
	panda_anchor.landed.connect(_on_panda_landed)
	map_canvas.refresh()
	_rebuild_route()
	if _points.is_empty():
		return
	_place_at_saved_level()
	PD.visit_level(_points[_at_index].level.id)
	camera.snap_to_target()
	PD.request_next_zone_reveal()


func _exit_tree() -> void:
	AM.stop_sfx(Constants.Sfx.FOOTSTEP)
	AM.stop_sfx(Constants.Sfx.LANDING)
	super._exit_tree()


func _input(event: InputEvent) -> void:
	if _revealing_island:
		get_viewport().set_input_as_handled()
		return
	if dialog_manager.is_open or _leaving:
		camera.cancel_input()
		return
	if event is InputEventMouse or event is InputEventGesture \
			or event is InputEventScreenTouch or event is InputEventScreenDrag:
		camera.handle_input(event, map_ui.contains_pointer(event.position))


func _unhandled_key_input(event: InputEvent) -> void:
	if _leaving:
		return
	if _revealing_island:
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and not event.is_echo() and map_ui.is_level_preview_visible() and not dialog_manager.is_open:
		get_viewport().set_input_as_handled()
		_clear_selection()
		return
	super._unhandled_key_input(event)


# --- Handlers ---

func _on_zone_reveal_requested(zone: ZoneData) -> void:
	if _revealing_island or _leaving or dialog_manager.is_open:
		return
	_revealing_island = true
	camera.cancel_input()
	_clear_selection()
	map_ui.set_cinematic_active(true)
	var original_position: Vector2 = camera.global_position
	var original_zoom: Vector2 = camera.zoom
	var island: MapIsland = map_canvas.island_for_zone(zone.id)
	await camera.frame_island(island.get_global_rect())
	await island.reveal()
	SB.zone_reveal_completed.emit(zone.id)
	await get_tree().create_timer(0.55, false).timeout
	await camera.move_view(original_position, original_zoom)
	_revealing_island = false
	map_ui.set_cinematic_active(false)
	PD.request_next_zone_reveal()


func _on_selection_dismissed() -> void:
	_clear_selection()


func _on_level_play_requested(id: String) -> void:
	if _revealing_island or _travelling or _selected == null or _selected.id != id or dialog_manager.is_open or _leaving:
		return
	SB.level_requested.emit(id)


func _on_player_changed() -> void:
	if is_inside_tree():
		_refresh()


func _on_map_dialog_requested(scene_path: String) -> void:
	if _revealing_island or _leaving or dialog_manager.is_open:
		return
	_clear_selection()
	camera.cancel_input()
	await open_modal(load(scene_path) as PackedScene)



func _on_map_tapped(point: Vector2) -> void:
	var level: CampaignLevelData = map_canvas.level_at(point)
	if level != null:
		_on_level_selected(level.id)
		return
	var zone: ZoneData = map_canvas.zone_at(point)
	if zone != null and not PD.campaign.is_zone_available(zone):
		_show_zone_gate(zone)
		return
	_clear_selection()


func _on_level_selected(id: String) -> void:
	if _revealing_island or _leaving or dialog_manager.is_open:
		return
	var to: int = _point_index(id)
	if to < 0:
		return
	var destination: CampaignLevelData = _points[to].level
	_clear_selection()
	var zone: ZoneData = PD.campaign.zone_for_level(id)
	if not PD.campaign.is_zone_available(zone):
		_show_zone_gate(zone)
		return
	_selected = destination
	map_canvas.set_selected(destination)
	# Locked lessons can explain their prerequisite, but never move the panda.
	if not PD.campaign.is_level_unlocked(id):
		_show_card()
		return
	var path: Array[Vector2] = _path_to(to)
	camera.cancel_pointer()
	camera.arrive_to_point(map_canvas.get_global_transform() * _points[to].position + camera.follow_target_offset)
	_travelling = true
	panda_anchor.travel(path)


func _on_panda_arrived() -> void:
	_at_index = _point_route_indices.find(_route_indices.back())
	_travelling = false
	PD.visit_level(_points[_at_index].level.id)
	PD.select_level(_points[_at_index].level.id)
	if _selected == _points[_at_index].level:
		_show_card()


func _on_panda_stepped() -> void:
	AM.play_movement_sfx(Constants.Sfx.FOOTSTEP)


func _on_panda_landed() -> void:
	AM.play_movement_sfx(Constants.Sfx.LANDING)


func _on_level_requested(id: String) -> void:
	if _revealing_island or _leaving or _travelling or dialog_manager.is_open:
		return
	if not PD.select_level(id):
		return
	_leaving = true
	camera.cancel_input()
	var level: CampaignLevelData = PD.selected_level()
	var slots: Array[SkillSlotData] = PD.player.skill_slots.duplicate()
	var result: Dictionary = await dialog_manager.open_dialog(load(BATTLE_LOADING) as PackedScene, {
		"level": level,
		"title": LearningText.level_title(level, PD.campaign.learning_topic(level)),
		"slots": slots,
	})
	if not is_inside_tree() or _quitting:
		return
	var scene: PackedScene = result.get("scene")
	if scene == null:
		_leaving = false
		return
	var battle: BattleLevel = scene.instantiate() as BattleLevel
	battle.configure_entry(level, PD.effective_stats, slots, result["content"], result["visuals"])
	_clear_selection()
	get_tree().change_scene_to_node.call_deferred(battle)

# --- Public ---

func open_modal(scene: PackedScene, data: Dictionary = {}) -> Dictionary:
	if _revealing_island:
		return {}
	return await super.open_modal(scene, data)

# --- Private ---

func _rebuild_route() -> void:
	_points = map_canvas.points
	_route_points.clear()
	_point_route_indices.clear()
	for point: MapPointData in _points:
		_point_route_indices.append(_route_points.size())
		_route_points.append(point.position)
		_route_points.append_array(point.route_to_next)


func _place_at_saved_level() -> void:
	var id: String = PD.campaign.last_level_id
	var index: int = _point_index(id)
	_at_index = index if index >= 0 and PD.campaign.is_level_unlocked(id) else 0
	panda_anchor.place(_points[_at_index].position)


func _point_index(id: String) -> int:
	for index: int in _points.size():
		if _points[index].level.id == id:
			return index
	return -1


func _path_to(to: int) -> Array[Vector2]:
	var path: Array[Vector2] = []
	var target: int = _point_route_indices[to]
	var from: int = _point_route_indices[_at_index]
	var segment_start: int = from
	if _travelling:
		# Stay on the current edge, choosing its endpoint in the new direction.
		# Never search for a nearby button or cut across the authored route.
		var first: int = _route_indices[panda_anchor.current_segment]
		var second: int = _route_indices[panda_anchor.current_segment + 1]
		from = mini(first, second) if target <= mini(first, second) else maxi(first, second)
		segment_start = second if from == first else first
		path.append(_route_points[from])
	_route_indices = [segment_start]
	if _travelling:
		_route_indices.append(from)
	var step: int = 1 if target > from else -1
	for index: int in range(from + step, target + step, step):
		path.append(_route_points[index])
		_route_indices.append(index)
	if path.is_empty():
		path.append(_route_points[target])
		_route_indices.append(target)
	return path


func _show_card() -> void:
	if _selected == null or _leaving or dialog_manager.is_open:
		return
	var zone: ZoneData = PD.campaign.zone_for_level(_selected.id)
	if not PD.campaign.is_zone_available(zone):
		_show_zone_gate(zone)
		return
	map_ui.show_level_preview(_selected)
	AM.play_ui_sfx(Constants.Sfx.MENU_OPEN)


func _show_zone_gate(zone: ZoneData) -> void:
	if _leaving or dialog_manager.is_open:
		return
	_clear_selection()
	map_ui.show_zone_gate(zone)
	AM.play_ui_sfx(Constants.Sfx.MENU_OPEN)


func _clear_selection() -> void:
	_selected = null
	if map_ui.is_level_preview_visible():
		AM.play_ui_sfx(Constants.Sfx.MENU_CLOSE)
	map_ui.hide_level_preview()
	map_canvas.set_selected(null)


func _refresh() -> void:
	if map_canvas.refresh():
		_clear_selection()
		_rebuild_route()
		_travelling = false
		_place_at_saved_level()
		camera.snap_to_target()
