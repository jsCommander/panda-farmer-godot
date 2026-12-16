extends Node2D

# --- Constants ---

const WALK_SPEED: float = 275.0
const ADVANCED_START: float = 1408.0
const LOADOUT: PackedScene = preload("res://components/ui/ui_forest_loadout.tscn")

# --- @onready ---

@onready var walker: CharacterBody2D = %Walker
@onready var rig: PandaRig = %PandaRig
@onready var terrain: TileMapLayer = %Terrain
@onready var camera: Camera2D = %Camera
@onready var fog: ExplorationFog = %Fog
@onready var difficulty: Label = %Difficulty
@onready var activate_shrine_button: Button = %ActivateShrine
@onready var rematch_button: Button = %Rematch
@onready var destination_marker: DestinationMarker = %DestinationMarker
@onready var hud: CanvasLayer = %HUD
@onready var trial: ForestTrialScreen = %Trial
@onready var dialogs: DialogManager = %DialogManager
@onready var inventory: Button = %Inventory
@onready var party: Button = %Party

# --- State ---

var _rig_rest: Vector2
var _grid: AStarGrid2D = AStarGrid2D.new()
var _walkable: Array[Vector2i] = []
var _path: PackedVector2Array
var _path_index: int = 0
var _step_phase: float = 0.0
var _is_advanced: bool = false
var _shrines: Array[ExplorationShrine] = []
var _nearby_shrine: ExplorationShrine
var _encounters: Array[ForestEncounter] = []
var _encounter: ForestEncounter
var _retreated_from: ForestEncounter
var _formation: Array[int] = ForestTrial.DEFAULT_ROSTER.duplicate()
var _gear: int = ForestTrial.Gear.NONE

# --- Lifecycle ---

func _ready() -> void:
	add_to_group("level")
	_build_navigation()
	_rig_rest = rig.position - rig.transform * rig.standing_point()
	rig.position = _rig_rest
	camera.reset_smoothing()
	fog.reveal(walker.global_position)
	for shrine: ExplorationShrine in get_tree().get_nodes_in_group("exploration_shrine"):
		_shrines.append(shrine)
		shrine.activated.connect(_on_shrine_activated)
	activate_shrine_button.pressed.connect(_on_activate_shrine_pressed)
	for encounter: ForestEncounter in get_tree().get_nodes_in_group("forest_encounter"):
		_encounters.append(encounter)
	trial.returned.connect(_on_trial_returned)
	rematch_button.pressed.connect(_on_rematch_pressed)
	inventory.pressed.connect(_on_loadout_pressed.bind(true))
	party.pressed.connect(_on_loadout_pressed.bind(false))
	_update_shrine_prompt()


func _physics_process(delta: float) -> void:
	if _encounter != null:
		return
	var previous: Vector2 = walker.global_position
	var direction: Vector2 = _walking_direction()
	if not direction.is_zero_approx():
		if not _path.is_empty():
			destination_marker.clear()
		_path.clear()
		walker.velocity = direction * WALK_SPEED
		walker.move_and_slide()
	else:
		_follow_path(WALK_SPEED * delta)
	_animate_step(previous.distance_to(walker.global_position), delta)
	fog.reveal(walker.global_position)
	_update_difficulty()
	_update_shrine_prompt()
	if _retreated_from != null and not _retreated_from.is_near(walker.global_position):
		_retreated_from = null
		rematch_button.hide()
	for encounter: ForestEncounter in _encounters:
		if encounter.advance(walker.global_position, delta, _find_route):
			_enter_trial(encounter)
			return


func _unhandled_input(event: InputEvent) -> void:
	if _encounter != null:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		if _nearby_shrine != null:
			_on_activate_shrine_pressed()
			get_viewport().set_input_as_handled()
		return
	var viewport_point: Vector2
	if event is InputEventScreenTouch and event.pressed:
		viewport_point = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		viewport_point = event.position
	else:
		return
	var target: Vector2 = get_canvas_transform().affine_inverse() * viewport_point
	_path = _find_route(walker.global_position, target)
	_path_index = 0
	if not _path.is_empty():
		destination_marker.ping(_path[-1])
	get_viewport().set_input_as_handled()


# --- Handlers ---

func _on_activate_shrine_pressed() -> void:
	if _nearby_shrine != null:
		_nearby_shrine.activate(walker.global_position)


func _on_shrine_activated(area: Rect2) -> void:
	fog.light_area(area)
	_update_shrine_prompt()


func _on_loadout_pressed(show_inventory: bool) -> void:
	if dialogs.is_open:
		return
	var changes: Dictionary = await dialogs.open_dialog(LOADOUT, {
		"inventory": show_inventory, "formation": _formation, "gear": _gear}, true)
	if not changes.is_empty():
		_formation.assign(changes["formation"])
		_gear = changes["gear"]


func _on_trial_returned(victory: bool) -> void:
	if victory:
		_encounter.hide()
	else:
		_retreated_from = _encounter
		rematch_button.show()
	_encounter = null
	hud.show()


func _on_rematch_pressed() -> void:
	if _retreated_from != null:
		_enter_trial(_retreated_from)


# --- Private ---

func _build_navigation() -> void:
	_grid.region = terrain.get_used_rect()
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for y: int in range(_grid.region.position.y, _grid.region.end.y):
		for x: int in range(_grid.region.position.x, _grid.region.end.x):
			var cell: Vector2i = Vector2i(x, y)
			var tile: TileData = terrain.get_cell_tile_data(cell)
			var walkable: bool = tile != null and tile.get_custom_data("walkable") == true
			_grid.set_point_solid(cell, not walkable)
			if walkable:
				_walkable.append(cell)
	assert(not _walkable.is_empty(), "Living Forest needs walkable tiles.")


func _find_route(origin: Vector2, target: Vector2) -> PackedVector2Array:
	var path: PackedVector2Array = PackedVector2Array()
	var start: Vector2i = terrain.local_to_map(terrain.to_local(origin))
	var goal: Vector2i = terrain.local_to_map(terrain.to_local(target))
	if not _grid.is_in_boundsv(goal) or _grid.is_point_solid(goal):
		var closest: float = INF
		for cell: Vector2i in _walkable:
			var distance: float = terrain.to_global(terrain.map_to_local(cell)).distance_squared_to(target)
			if distance < closest:
				closest = distance
				goal = cell
		target = terrain.to_global(terrain.map_to_local(goal))
	var cells: Array[Vector2i] = _grid.get_id_path(start, goal)
	if cells.is_empty():
		return path
	# Enter the next tile through its center. Skipping the origin's center
	# prevents a pursuing monster from turning back every time it replans.
	for index: int in range(1, cells.size()):
		path.append(terrain.to_global(terrain.map_to_local(cells[index])))
	var center: Vector2 = terrain.map_to_local(goal)
	var safe_margin: Vector2 = Vector2(terrain.tile_set.tile_size) * 0.5 - Vector2(17, 17)
	var safe_target: Vector2 = terrain.to_local(target).clamp(center - safe_margin, center + safe_margin)
	path.append(terrain.to_global(safe_target))
	return path


func _walking_direction() -> Vector2:
	var keyboard: Vector2 = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var wasd: Vector2 = Vector2(
		int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
		int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W)))
	return (keyboard + wasd).limit_length()


func _follow_path(distance_left: float) -> void:
	while _path_index < _path.size():
		var target: Vector2 = _path[_path_index]
		var distance_to_target: float = walker.global_position.distance_to(target)
		if distance_to_target > distance_left:
			walker.global_position = walker.global_position.move_toward(target, distance_left)
			return
		walker.global_position = target
		distance_left -= distance_to_target
		_path_index += 1
	_path.clear()


func _animate_step(distance_moved: float, delta: float) -> void:
	if distance_moved > 0.01:
		_step_phase = fmod(_step_phase + distance_moved * 0.055, TAU)
		rig.position.y = _rig_rest.y - absf(sin(_step_phase)) * 9.0
	else:
		_step_phase = 0.0
		rig.position.y = move_toward(rig.position.y, _rig_rest.y, 100.0 * delta)


func _update_difficulty() -> void:
	var advanced: bool = walker.position.x >= ADVANCED_START
	if _is_advanced == advanced:
		return
	_is_advanced = advanced
	difficulty.text = "Продвинутый участок" if advanced else "Начальный участок"


func _update_shrine_prompt() -> void:
	_nearby_shrine = null
	for shrine: ExplorationShrine in _shrines:
		if shrine.can_activate(walker.global_position):
			_nearby_shrine = shrine
			break
	activate_shrine_button.visible = _nearby_shrine != null
	rematch_button.visible = _retreated_from != null and _nearby_shrine == null


func _enter_trial(encounter: ForestEncounter) -> void:
	_encounter = encounter
	_retreated_from = null
	rematch_button.hide()
	encounter.enter()
	_path.clear()
	destination_marker.clear()
	hud.hide()
	trial.open_trial(_formation, _gear, encounter.advanced, encounter.leader)
