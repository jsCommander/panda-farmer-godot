extends Node

# --- State ---

var _checks: int = 0
var _failures: int = 0
var _taps: int = 0
var _output: String

# --- Lifecycle ---

func _ready() -> void:
	if SD.enabled:
		push_error("Use -- --test-profile to protect real saves.")
		get_tree().quit(1)
		return
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			_output = argument.trim_prefix("--output=")
	if not _output.is_empty():
		DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()

# --- Private ---

func _run() -> void:
	PD.profile.restore({}, DR.campaign, DR.skills, DR.cosmetics)
	PD.selected_level_id = ""
	PD.selected_zone_id = ""
	var map: Node = load(Constants.MAP_SCENE).instantiate()
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	var camera: MapCamera = map.get_node("%MapCamera")
	var panda: MapPanda = map.get_node("%PandaAnchor")
	var ui: MapUI = map.get_node("%UI")
	var manager: DialogManager = map.dialog_manager
	camera.tapped.connect(func(_point: Vector2) -> void: _taps += 1)
	await _frames()
	_test_map_points(map)
	_test_travel_timing()
	var fresh: Dictionary = PD.profile.serialize()
	var panda_before: Vector2 = panda.position
	var origin: Vector2 = camera.position
	_capture("00-map-start")
	await _drag(Vector2(1500, 900), Vector2(1100, 650))
	_check(camera.position.is_equal_approx(origin + Vector2(400, 250)), "Dragging moves the map by the pointer displacement")
	_check(_taps == 0 and not manager.is_open and panda.position == panda_before,
		"Releasing a drag over map content never selects a point or moves the panda")
	var manual: Vector2 = camera.position
	SB.profile_changed.emit()
	await _frames(12)
	_check(camera.position.is_equal_approx(manual), "Manual browsing survives following frames and profile refreshes without snapping back")
	_capture("01-free-pan")
	await _test_scroll_inputs(camera)
	await _test_touch_drag(camera)
	await _test_zoomed_drag(camera)
	await _test_ui_and_modal(map, camera, ui, manager)
	_check(PD.profile.serialize() == fresh and panda.position == panda_before,
		"Browsing does not spend currency, unlock content, change saved selection or move the panda")
	for corner: Vector2 in [Vector2(-10000, -10000), Vector2(10000, -10000), Vector2(10000, 10000), Vector2(-10000, 10000)]:
		await _pan_to(camera, corner)
		_check(camera.position.x >= 0.0 and camera.position.y >= 0.0
			and camera.position.x <= camera.world_size.x and camera.position.y <= camera.world_size.y,
			"Free scrolling keeps its center over the map, with sea visible beyond its edges: " + str(corner))
	await _pan_to(camera, Vector2(3340, 760))
	manual = camera.position
	await _click_at(get_viewport().get_visible_rect().size * 0.5)
	_check(ui.is_level_preview_visible() and ui.level_card.level_title.text == Constants.HIDDEN_MAP_TITLE
		and not ui.level_card.play_button.visible and not manager.is_open and not get_tree().paused,
		"A distant locked island remains a concealed gate even when freely browsed")
	_check(panda.position == panda_before and not map._travelling and PD.profile.serialize() == fresh,
		"Panning to and tapping a locked island never bypasses progression or starts travel")
	_capture("02-locked-island")
	ui.level_card.close_button.pressed.emit()
	await _frames()
	_check(camera.position.is_equal_approx(manual), "Dismissing a remote gate preserves the browsed view")
	# Fixture-only progression: all levels are legitimately unlocked, without disk writes.
	for level: CampaignLevelData in DR.campaign.all_levels():
		PD.profile.stars[level.id] = 3
	SB.profile_changed.emit()
	await _frames()
	_check(camera.position.is_equal_approx(manual), "Unlocking content does not steal the manually positioned camera")
	_test_route_reselection(map, panda, ui)
	var markers: Array[LevelMarker] = []
	for island: MapIsland in map.map_canvas._islands:
		markers.append_array(island._markers)
	var last: LevelMarker = markers.back()
	var last_position: Vector2 = map._points.back().position
	var destination: String = last.level.id
	await _pan_to(camera, last_position)
	_check(not get_viewport().get_visible_rect().has_point(panda.get_global_transform_with_canvas().origin),
		"The last island can be browsed while the panda remains at the first location off screen")
	_capture("03-distant-level")
	await _click_at(last.get_global_transform_with_canvas() * (last.size * 0.5))
	_check(map._travelling and not ui.is_level_preview_visible()
		and camera._current_mode == CameraMan.CameraMode.ARRIVE_TO_POINT
		and camera._arrive_point.is_equal_approx(last_position + camera.follow_target_offset),
		"One tap sends the camera directly to the destination while the panda independently travels its distance-timed route")
	_capture("03b-travelling-without-card")
	_check(await _wait_for(func() -> bool: return not map._travelling and ui.is_level_preview_visible()),
		"A single distant selection reaches its destination without adjacent selections")
	_check(map._points[map._at_index].level.id == destination and panda.position.is_equal_approx(last_position)
		and get_tree().current_scene == map and manager.dialog_root.get_child_count() == 0
		and not manager.is_open and not get_tree().paused,
		"Arrival shows one inline preview without a modal, pause, dimmer or automatic battle")
	_check(ui.level_card.level_title.text == last.level.display_name and not ui.level_card.play_button.disabled,
		"The far destination has its real description and explicit enabled battle button")
	_check(await _wait_for(func() -> bool:
		return camera.global_position.distance_to(panda.global_position + camera.follow_target_offset) < 2.0),
		"Kit camera smoothly arrives at the selected level with its fixed offset")
	_capture("04-distant-level-card")
	_check_composition(panda, ui)
	var profile_before: Dictionary = PD.profile.serialize()
	await _click_at(ui.level_card.level_description.get_global_rect().get_center())
	_check(ui.is_level_preview_visible() and PD.profile.serialize() == profile_before and not map._travelling,
		"Preview text consumes its own taps without moving the panda or starting a battle")
	await _wheel(ui.level_card.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	_check(ui.is_level_preview_visible(), "Scrolling over the preview does not scroll or dismiss the map behind it")
	manual = camera.position
	await _drag(Vector2(500, 900), Vector2(300, 800))
	_check(camera.position.distance_to(manual) > 50.0 and not manager.is_open and not ui.is_level_preview_visible(),
		"Dragging the unobscured map dismisses the preview and resumes free browsing immediately")
	await _pan_to(camera, last_position)
	await _click_at(last.get_global_transform_with_canvas() * (last.size * 0.5))
	_check(await _wait_for(func() -> bool: return ui.is_level_preview_visible() and not map._travelling),
		"The current far location remains selectable after browsing")
	await _test_live_selection(map, camera, panda, ui)
	await _pan_to(camera, last_position)
	await _click_at(last.get_global_transform_with_canvas() * (last.size * 0.5))
	await _wait_for(func() -> bool: return ui.is_level_preview_visible() and not map._travelling)
	var play: Button = ui.level_card.play_button
	await _click_at(play.get_global_transform_with_canvas() * (play.size * 0.5))
	_check(await _wait_for(func() -> bool: return get_tree().current_scene != null and get_tree().current_scene.name == "BattleLevel"),
		"Only the card's explicit Play button enters combat")
	_check(PD.selected_level_id == destination and get_tree().current_scene.battle.id == destination,
		"Battle starts at the distant selected level, not an intermediate route point")
	_capture("05-battle-from-distant-level")
	await _cleanup()


func _test_map_points(map: Node) -> void:
	var levels: Array[CampaignLevelData] = DR.campaign.all_levels()
	_check(map._points.size() == levels.size() and levels.size() == 35,
		"The map assembles one point per campaign level from the five island arrays")
	_check(is_same(map._points, map.map_canvas.points)
		and is_same(map._points, map.map_canvas.connections._points),
		"Drawing and navigation share the same final point array, not separate marker/link collections")
	var index: int = 0
	for island: MapIsland in map.map_canvas._islands:
		_check(not island.has_node("Route") and island.points.size() == island._markers.size(),
			"Island markers are only views of its typed points; islands own no separate route: " + island.zone.id)
		for local_index: int in island.points.size():
			var authored: MapPointData = island.points[local_index]
			var point: MapPointData = map._points[index]
			var marker: LevelMarker = island._markers[local_index]
			var expected: Vector2 = map.map_canvas.get_global_transform().affine_inverse() * island.get_global_transform() * authored.position
			_check(point.level == levels[index] and point.level == authored.level and point.position.is_equal_approx(expected),
				"Each point carries its campaign level and map-local coordinate: " + point.level.id)
			_check(point != authored and marker.position + marker.size * 0.5 == authored.position,
				"Coordinate conversion leaves shared authored resources immutable and renders the marker from the data: " + point.level.id)
			index += 1
	var first_marker: LevelMarker = map.map_canvas._islands[0]._markers[0]
	var marker_position: Vector2 = first_marker.position
	var point_position: Vector2 = map._points[0].position
	first_marker.position += Vector2(30, -20)
	_check(map._points[0].position == point_position and map.map_canvas.connections._points[0].position == point_position,
		"Moving a visual marker does not redefine the route or the panda's destination")
	first_marker.position = marker_position
	# A fresh, scene-local fixture exercises assembly without starting another BaseLevel.
	var fixture: Node = load(Constants.MAP_SCENE).instantiate()
	var canvas: MapCanvas = fixture.get_node("MapWorld")
	canvas.get_node("Connections").owner = canvas
	fixture.remove_child(canvas)
	fixture.free()
	canvas.get_node("PandaAnchor").free()
	var forest: MapIsland = canvas.get_node("Forest")
	canvas.move_child(forest, canvas.get_child_count() - 1)
	canvas.position = Vector2(83, 19)
	canvas.scale = Vector2(1.25, 1.25)
	forest.position += Vector2(150, -75)
	canvas.hide()
	add_child(canvas)
	_check(canvas.points.size() == 35 and canvas.points[0].level == levels[0]
		and canvas.points[-1].level == levels[-1], "Campaign order is independent of island order in the scene tree")
	_check(canvas.points[0].position.is_equal_approx(forest.position + forest.points[0].position)
		and forest.points[0].position == map.map_canvas._islands[0].points[0].position,
		"Moved islands are converted into map-local coordinates once, without double-applying the map transform or mutating resources")
	canvas.free()


func _test_route_reselection(map: Node, panda: MapPanda, ui: MapUI) -> void:
	var start: int = map._at_index
	map._on_level_selected(map._points[2].level.id)
	panda._travel.pause()
	panda._travel.custom_step(0.1)
	var before: Vector2 = panda.position
	_check(panda.current_segment == 0 and not before.is_equal_approx(map._points[0].position),
		"Reselection fixture begins between the first two route points")
	map._on_level_selected(map._points[-1].level.id)
	_check(panda.position == before and map._route_indices[0] == 0 and map._route_indices[1] == 1,
		"A farther selection continues toward the next point even when the previous point is nearer")
	panda._travel.pause()
	panda._travel.custom_step(0.01)
	_check(panda.position.distance_to(map._points[1].position) < before.distance_to(map._points[1].position),
		"Same-direction reselection never returns to the closest previous marker")
	before = panda.position
	map._on_level_selected(map._points[0].level.id)
	_check(panda.position == before and map._route_indices == [1, 0],
		"Reversing mid-edge uses the other endpoint of that same edge without snapping")
	panda._travel.pause()
	panda._travel.custom_step(0.01)
	before = panda.position
	map._on_level_selected(map._points[-1].level.id)
	_check(panda.position == before and map._route_indices[0] == 0 and map._route_indices[1] == 1,
		"Repeated reversals preserve the active edge rather than searching all map points")
	panda._travel.pause()
	panda._travel.custom_step(0.5)
	var first: int = map._route_indices[panda.current_segment]
	var second: int = map._route_indices[panda.current_segment + 1]
	_check(first > 1 and second == first + 1 and not ui.is_level_preview_visible(),
		"A long trip tracks its actual current edge after crossing intermediate points, without showing a premature card")
	before = panda.position
	map._on_level_selected(map._points[start].level.id)
	_check(panda.position == before and map._route_indices[0] == second and map._route_indices[1] == first,
		"A late reversal starts with the endpoint behind the panda on its actual current edge")
	panda._travel.pause()
	panda._travel.custom_step(1.1)
	_check(not map._travelling and map._at_index == start and panda.position.is_equal_approx(map._points[start].position),
		"The replacement route arrives exactly at its final coordinate")
	map._clear_selection()


func _test_travel_timing() -> void:
	var panda: MapPanda = preload("res://components/world/map_panda.tscn").instantiate()
	panda.visible = false
	add_child(panda)
	var arrivals: Array[bool] = []
	panda.arrived.connect(func() -> void: arrivals.append(true))
	var origin: Vector2 = panda.position
	for sample: Vector2 in [Vector2(60, 0.5), Vector2(1350, 0.75), Vector2(12000, 1.0)]:
		arrivals.clear()
		var destination: Vector2 = origin + Vector2(sample.x, 0)
		panda.place(origin)
		panda.travel([destination])
		panda._travel.pause()
		panda._travel.custom_step(sample.y - 0.01)
		_check(arrivals.is_empty(), "Travel cannot finish before its distance-based duration: " + str(sample))
		panda._travel.custom_step(0.02)
		_check(arrivals.size() == 1 and panda.position.is_equal_approx(destination),
			"Travel arrives once at the expected time, with a 0.5-second floor and 1-second cap: " + str(sample))
	# A multi-leg trip eases once and crosses its intermediate marker at full speed.
	panda.place(origin)
	panda.travel([origin, origin + Vector2(1200, 0), origin + Vector2(2400, 0)])
	panda._travel.pause()
	panda._travel.custom_step(0.25)
	_check(panda.position.x > origin.x and panda.position.x < origin.x + 600,
		"A route accelerates gently instead of starting at full speed")
	panda._travel.custom_step(0.25)
	_check(panda.position.is_equal_approx(origin + Vector2(1200, 0)),
		"The shared distance tween crosses intermediate markers without restarting its easing")
	panda._travel.custom_step(0.25)
	_check(panda.position.x > origin.x + 1800 and panda.position.x < origin.x + 2400,
		"A route decelerates gently before arrival")
	panda.place(origin)
	arrivals.clear()
	panda.travel([origin, origin])
	_check(arrivals.size() == 1 and panda.position == origin, "A zero-length route arrives once without a delayed tween")
	panda.travel([])
	_check(arrivals.size() == 2, "An empty route also completes synchronously")
	panda.free()


func _check_composition(panda: MapPanda, ui: MapUI) -> void:
	var screen: Rect2 = get_viewport().get_visible_rect()
	var card: Rect2 = ui.level_card.get_global_rect()
	var composition: Rect2 = ui.panda_slot.get_global_rect().merge(card)
	var feet: Vector2 = panda.get_global_transform_with_canvas().origin
	_check(screen.encloses(card) and is_equal_approx(composition.get_center().x, screen.get_center().x),
		"Panda space and card form a horizontally centered composition fully on screen")
	_check(feet.x < screen.size.x * 0.4 and feet.x + 80 < card.position.x
		and card.position.y >= 184 and not card.intersects(ui.actions.get_global_rect())
		and not card.intersects(ui.panda_status.get_global_rect()),
		"Panda stays left of the description, with separation and no header overlap")


func _test_live_selection(map: Node, camera: MapCamera, panda: MapPanda, ui: MapUI) -> void:
	# No modal closes first: another point can be selected while this preview is open.
	var next: MapPointData = map._points[-2]
	camera.snap_to_target()
	var point: Vector2 = map.map_canvas.get_global_transform_with_canvas() * next.position
	_check(get_viewport().get_visible_rect().has_point(point) and not ui.contains_pointer(point),
		"An adjacent marker remains tappable beside the open preview")
	await _click_at(point)
	_check(await _wait_for(func() -> bool: return not map._travelling and map._points[map._at_index].level.id == next.level.id),
		"Selecting another map point replaces the preview and travels without closing a modal first")
	_check(ui.level_card.level_title.text == next.level.display_name and not get_tree().paused,
		"Replacement preview contains the newly selected level and never pauses travel")
	map._on_level_selected(map._points[0].level.id)
	ui.level_card.play_button.pressed.emit()
	_check(map._travelling and not ui.is_level_preview_visible() and not map.dialog_manager.is_open
		and get_tree().current_scene == map,
		"A new selection immediately hides the old preview; travel stays interactive and stale Play cannot start combat")
	_capture("08-reselection-without-card")
	map._on_level_selected(next.level.id)
	_check(await _wait_for(func() -> bool: return not map._travelling and map._points[map._at_index].level.id == next.level.id),
		"A second destination can replace an in-flight trip without a modal blocking the request")
	_check(ui.level_card.level_title.text == next.level.display_name and not ui.level_card.play_button.disabled,
		"The cancelled trip cannot reopen stale content or leave Play disabled after the replacement arrives")
	map.open_pause()
	var selected_before: String = map._selected.id
	ui.level_card.play_button.pressed.emit()
	map._on_level_selected(map._points[0].level.id)
	_check(map.dialog_manager.is_open and get_tree().paused and not map._travelling
		and get_tree().current_scene == map and map._selected.id == selected_before,
		"Real pause dialogs still block preview actions and destination changes, including direct signal emissions")
	map.dialog_manager.current_dialog.close_dialog({"resume": true})
	_check(ui.is_level_preview_visible() and not get_tree().paused,
		"Resuming a real pause preserves the selected inline preview")
	map._on_level_selected(map._points[0].level.id)
	var escape_during_trip: InputEventMouseButton = InputEventMouseButton.new()
	escape_during_trip.position = Vector2(8, get_viewport().get_visible_rect().size.y - 8)
	escape_during_trip.button_index = MOUSE_BUTTON_LEFT
	escape_during_trip.pressed = true
	get_viewport().push_input(escape_during_trip, true)
	escape_during_trip = escape_during_trip.duplicate()
	escape_during_trip.pressed = false
	get_viewport().push_input(escape_during_trip, true)
	await _wait_for(func() -> bool: return not map._travelling)
	_check(not ui.is_level_preview_visible() and map._selected == null and not map.dialog_manager.is_open,
		"Clearing selection in transit prevents the arrival callback from reopening a cancelled preview")
	map._on_level_selected(next.level.id)
	await _wait_for(func() -> bool: return not map._travelling)
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1024, 768), Vector2i(1920, 1080)]:
		get_window().size = resolution
		ui.show_level_preview(next.level)
		await _frames()
		camera.snap_to_target()
		_check_composition(panda, ui)
		_capture("06-composition-%dx%d" % [resolution.x, resolution.y])
		for lesson: CampaignLevelData in DR.campaign.all_levels():
			ui.show_level_preview(lesson)
			await _frames(3)
			camera.snap_to_target()
			_check_composition(panda, ui)
			var card: MapLevelCard = ui.level_card
			_check(card.level_title.text == lesson.display_name and card.level_description.text == lesson.description
				and card.topic_tags.get_child_count() == lesson.topic_tag.split(" · ", false).size()
				and card.best_stars.value == 3 and not card.play_button.disabled,
				"Every unlocked lesson retains its authored title, description, separate tags, rating and Play action: " + lesson.id)
			_check(card.get_global_rect().encloses(card.play_button.get_global_rect())
				and card.play_button.size.y >= 112 and card.level_description.get_theme_font_size("font_size") >= 32,
				"All level content fits above the large action at " + str(resolution) + ": " + lesson.id)
			if resolution.x == 960 and lesson.id in ["meadow", "forest_adjectives", "pastures", "space_gaps", "numbers_boss"]:
				_capture("07-full-preview-" + lesson.id)
	get_window().size = Vector2i(1280, 720)
	await _frames()
	var escape: InputEventKey = InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	get_viewport().push_input(escape, true)
	await _frames()
	_check(not ui.is_level_preview_visible() and not map.dialog_manager.is_open and not get_tree().paused,
		"Escape dismisses the inline preview before opening the real pause menu")


func _test_scroll_inputs(camera: MapCamera) -> void:
	var point: Vector2 = get_viewport().get_visible_rect().size * 0.5
	for button: MouseButton in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_RIGHT, MOUSE_BUTTON_WHEEL_LEFT]:
		var before_wheel: Vector2 = camera.position
		await _wheel(point, button)
		var direction: Vector2 = Vector2.DOWN if button == MOUSE_BUTTON_WHEEL_DOWN else Vector2.UP
		if button in [MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			direction = Vector2.LEFT if button == MOUSE_BUTTON_WHEEL_LEFT else Vector2.RIGHT
		_check(camera.position.is_equal_approx(before_wheel + direction * camera.scroll_step / camera.zoom),
			"Wheel input pans in the requested direction without zooming: " + str(button))
	var before: Vector2 = camera.position
	await _wheel(point, MOUSE_BUTTON_WHEEL_DOWN, true)
	_check(camera.position.is_equal_approx(before + Vector2(camera.scroll_step / camera.zoom.x, 0)),
		"Shift-wheel scrolls horizontally")
	before = camera.position
	await _gesture(point, Vector2(2, 1))
	_check(camera.position.is_equal_approx(before + Vector2(2, 1) * camera.scroll_step / camera.zoom),
		"Trackpad pan gestures support both map axes")
	_button(point, true)
	_check(camera.pointer_down, "A pointer press arms tap/drag detection")
	await _wheel(point, MOUSE_BUTTON_WHEEL_DOWN)
	_button(point, false)
	_check(not camera.pointer_down and _taps == 0, "Scrolling cancels a pending click instead of selecting on release")


func _test_touch_drag(camera: MapCamera) -> void:
	_check(Input.emulate_mouse_from_touch, "Primary touch uses the existing engine mouse-emulation contract")
	var before: Vector2 = camera.position
	var from: Vector2 = Vector2(1500, 850)
	var to: Vector2 = Vector2(1250, 700)
	var scale: Vector2 = Vector2(get_window().size) / get_viewport().get_visible_rect().size
	var press: InputEventScreenTouch = InputEventScreenTouch.new()
	press.index = 0
	press.position = from * scale
	press.pressed = true
	Input.parse_input_event(press)
	await _frames(1)
	for step: int in range(1, 7):
		var drag: InputEventScreenDrag = InputEventScreenDrag.new()
		drag.index = 0
		drag.position = from.lerp(to, float(step) / 6.0) * scale
		drag.relative = (to - from) * scale / 6.0
		Input.parse_input_event(drag)
		await _frames(1)
	press = press.duplicate()
	press.position = to * scale
	press.pressed = false
	Input.parse_input_event(press)
	await _frames()
	_check(camera.position.distance_to(before) > 100.0 and _taps == 0 and not camera.pointer_down,
		"A native touch swipe pans the map through engine emulation without becoming a level tap")


func _test_zoomed_drag(camera: MapCamera) -> void:
	var original: Vector2 = camera.zoom
	camera.zoom = Vector2(2, 2)
	await _frames()
	var before: Vector2 = camera.position
	await _drag(Vector2(1500, 850), Vector2(1300, 750))
	_check(camera.position.is_equal_approx(before + Vector2(100, 50)), "Drag distance respects camera zoom")
	camera.zoom = original
	await _frames()


func _test_ui_and_modal(map: Node, camera: MapCamera, ui: MapUI, manager: DialogManager) -> void:
	var point: Vector2 = ui.panda_status.get_global_transform_with_canvas() * (ui.panda_status.size * 0.5)
	var before: Vector2 = camera.position
	await _wheel(point, MOUSE_BUTTON_WHEEL_DOWN)
	await _gesture(point, Vector2(2, 2))
	await _drag(point, point + Vector2(400, 250))
	_check(camera.position.is_equal_approx(before) and not camera.pointer_down,
		"Wheel, trackpad and drags beginning over HUD do not scroll the map or leave a held pointer")
	point = get_viewport().get_visible_rect().size * 0.5
	_button(point, true)
	map.open_pause()
	_check(manager.is_open and not camera.pointer_down, "Opening a modal cancels an in-flight map gesture even though the map is paused")
	await _wheel(point, MOUSE_BUTTON_WHEEL_DOWN)
	await _gesture(point, Vector2(3, 2))
	_motion(point + Vector2(100, 100), Vector2(100, 100), true)
	_button(point, false)
	_check(camera.position.is_equal_approx(before), "An open modal blocks every map scrolling input")
	manager.current_dialog.close_dialog({"resume": true})
	await _frames()
	_motion(point + Vector2(200, 100), Vector2(100, 0))
	_check(camera.position.is_equal_approx(before) and not camera.pointer_down,
		"Closing a modal does not resume a stale drag")
	_button(point, true)
	camera.notification(NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_motion(point + Vector2(300, 100), Vector2(100, 0))
	_button(point + Vector2(300, 100), false)
	_check(camera.position.is_equal_approx(before) and not camera.pointer_down and _taps == 0,
		"Losing window focus cancels the gesture without scrolling or selecting on a later release")


func _pan_to(camera: MapCamera, point: Vector2) -> void:
	var delta: Vector2 = (point - camera.get_screen_center_position()) * camera.zoom / camera.scroll_step
	await _gesture(get_viewport().get_visible_rect().size * 0.5, delta)


func _gesture(point: Vector2, delta: Vector2) -> void:
	var event: InputEventPanGesture = InputEventPanGesture.new()
	event.position = point
	event.delta = delta
	get_viewport().push_input(event, true)
	await _frames()


func _wheel(point: Vector2, button: MouseButton, shift: bool = false) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = point
	event.button_index = button
	event.shift_pressed = shift
	event.pressed = true
	event.factor = 1.0
	get_viewport().push_input(event, true)
	await _frames()


func _drag(from: Vector2, to: Vector2) -> void:
	_motion(from, Vector2.ZERO)
	_button(from, true)
	var last: Vector2 = from
	for step: int in range(1, 7):
		var point: Vector2 = from.lerp(to, float(step) / 6.0)
		_motion(point, point - last, true)
		last = point
		await _frames(1)
	_button(to, false)
	await _frames()


func _motion(point: Vector2, relative: Vector2, held: bool = false) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = point
	event.relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	get_viewport().push_input(event, true)


func _button(point: Vector2, pressed: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	get_viewport().push_input(event, true)


func _click_at(point: Vector2) -> void:
	_motion(point, Vector2.ZERO)
	_button(point, true)
	_button(point, false)
	await _frames(2)


func _frames(count: int = 6) -> void:
	for frame: int in count:
		await get_tree().process_frame


func _wait_for(condition: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + 3000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return condition.call()


func _capture(label: String) -> void:
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		return
	RenderingServer.force_draw(false)
	_check(get_viewport().get_texture().get_image().save_png(_output.path_join(label + ".png")) == OK, "Capture " + label)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)


func _cleanup() -> void:
	get_tree().current_scene.queue_free()
	await _frames()
	AM.shutdown()
	await get_tree().create_timer(0.1).timeout
	print("Map navigation: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)
