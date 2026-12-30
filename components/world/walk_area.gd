class_name WalkArea extends Control

# --- Enums ---

enum Place { CHEST, MAGIC, RECIPES, FIRE, PETS, MERCHANT, SMITH, SHELF, COUNTER, POTION, ORE, HEARTH, ANVIL, HAMMER, ESSENCE, METALS, INGOTS, DOOR, COAL, CABIN, CAPTAIN, HELM, NONE }

# --- Constants ---

const CAMERA_OFFSET: Vector3 = Vector3(0, 7.6, 8.6)
const GLINT: Texture2D = preload("res://assets/images/workshop/glint.png")
const FLOOR: Texture2D = preload("res://assets/images/places/floor.png")
const PINE: Texture2D = preload("res://assets/images/places/prop_pine.png")

# --- Signals ---

signal reached(place: Place)
signal departed

# --- @onready ---

@onready var AM: GameAudioManager = Services.require(Constants.SERVICE_AUDIO) as GameAudioManager
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var world: SubViewport = %World
@onready var portrait: SubViewport = %Portrait
@onready var camera: Camera3D = %Camera
@onready var feet: Node3D = %Feet
@onready var hero: Sprite3D = %Hero
@onready var hero_shadow: Sprite3D = %Shadow
@onready var panda: MapPanda = %Panda
@onready var compass: IslandCompass = %Compass
@onready var bubble: TextureRect = %Bubble
@onready var line: Label = %Line

# --- State ---

var location: Vector2
var places: Dictionary[Place, Vector2] = {}
var _objects: Dictionary[Place, Sprite3D] = {}
var _decor: Array[Sprite3D] = []
var _grounding: GroundedSprite = GroundedSprite.new()
var _glints: Dictionary[Place, Sprite3D] = {}
var _hovered: Place = Place.NONE
var _shelf_stock: Array[Sprite3D] = []
var _pins: Dictionary[Vector2, Texture2D] = {}
var _grid: AStarGrid2D = AStarGrid2D.new()
var _route: PackedVector2Array
var _target: Place = Place.NONE
var _running: bool
var _stride: float
var _heading: float
var _speaker: Place
var _remaining: float
var _extent: Vector2
var _clock: float

# --- Lifecycle ---

func _ready() -> void:
	hero.texture = portrait.get_texture()
	_grounding.configure(hero_shadow, hero.pixel_size * GroundedSprite.PANDA_WIDTH)
	_grounding.light.paint(hero)
	compass.destination.connect(_on_destination)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or places.is_empty():
		return
	_clock += delta
	for place: Place in _glints:
		var glint: Sprite3D = _glints[place]
		var pulse: float = 1.0 + 0.17 * sin(_clock * 3 + place)
		glint.scale = Vector3.ONE * (1.55 if place == _hovered else pulse)
		glint.modulate.a = _objects[place].modulate.a
	_grounding.light.update()
	var direction: Vector2 = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	direction += Vector2(int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
		int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W)))
	var old: Vector2 = location
	var distance: float = minf(0.42, delta * 6.6)
	if not direction.is_zero_approx():
		_route.clear()
		_target = Place.NONE
		var step: Vector2 = direction.normalized() * distance
		for axis: int in 2:
			var point: Vector2 = location
			point[axis] += step[axis]
			var cell: Vector2i = Vector2i(point.round())
			if _grid.is_in_boundsv(cell) and not _grid.is_point_solid(cell):
				location = point
	elif not _route.is_empty():
		location = location.move_toward(_route[0], distance)
		if location.is_equal_approx(_route[0]):
			_route.remove_at(0)
	if old != location:
		if not _running:
			departed.emit()
			bubble.hide()
		_heading = (location - old).angle() + PI * 0.5
		if absf(location.x - old.x) > 0.001:
			hero.flip_h = location.x < old.x
		_stride += old.distance_to(location)
		if _stride > 1.42:
			_stride = 0
			AM.play_movement_sfx(Constants.Sfx.FOOTSTEP)
		feet.position = Vector3(location.x, 0, location.y)
		compass.track(location, _heading)
	_run(old != location)
	_grounding.track_companion(hero, panda, true)
	camera.position = camera.position.lerp(feet.position + CAMERA_OFFSET, 1.0 - exp(-delta * 6))
	for prop_sprite: Sprite3D in _decor:
		var offset: Vector3 = prop_sprite.position - feet.position
		var covers: bool = offset.z > 0 and offset.z < 5 and absf(offset.x) < 2.3
		prop_sprite.modulate.a = move_toward(prop_sprite.modulate.a, 0.26 if covers else 1.0, delta * 5)
	for item: Sprite3D in _shelf_stock:
		item.modulate.a = _objects[Place.SHELF].modulate.a
	if bubble.visible:
		_remaining -= delta
		bubble.visible = _remaining > 0
		bubble.position = (screen_point(_speaker, 1.0) - Vector2(310, 210)).clamp(Vector2.ZERO, size - bubble.size)
	if _route.is_empty() and _target != Place.NONE:
		var stop: Place = _target
		_target = Place.NONE
		_run(false)
		hero.flip_h = places[stop].x < location.x
		reached.emit(stop)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hovered = _at(event.position)
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if _hovered != Place.NONE else CURSOR_ARROW
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if compass.expanded:
			compass.expand(false)
			return
		var place: Place = _at(event.position)
		if place != Place.NONE:
			_go(places[place], place)
			return
		var origin: Vector3 = camera.project_ray_origin(event.position)
		var ray: Vector3 = camera.project_ray_normal(event.position)
		var hit: Vector3 = origin - ray * (origin.y / ray.y)
		_go(Vector2(hit.x, hit.z), Place.NONE)


func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.pressed and not event.echo and event.keycode == KEY_E:
		var nearest: Place = _near(location, 3.2)
		if nearest != Place.NONE:
			get_viewport().set_input_as_handled()
			_go(places[nearest], nearest)

# --- Handlers ---

func _on_destination(point: Vector2) -> void:
	var place: Place = _near(point, 0.08 * _extent.x * 3)
	_go(point if place == Place.NONE else places[place], place)

# --- Public ---

func build_deck() -> void:
	var extent: Vector2i = Vector2i(12, 6)
	_grid_setup(extent)
	camera.fov = 58.0
	camera.v_offset = 1.05
	var sea: PlaneMesh = PlaneMesh.new()
	sea.size = Vector2(420, 420)
	sea.material = _grounding.light.surface(preload("res://assets/images/world_map/sea.png"), Color.WHITE, Vector2(21, 36))
	var ocean: MeshInstance3D = MeshInstance3D.new()
	ocean.mesh = sea
	ocean.position.y = -0.95
	world.add_child(ocean)
	var deck: PlaneMesh = PlaneMesh.new()
	deck.size = Vector2(27, 15.2)
	deck.material = _grounding.light.surface(preload("res://assets/images/ship/deck.png"))
	var top: MeshInstance3D = MeshInstance3D.new()
	top.mesh = deck
	world.add_child(top)
	for z: int in range(-6, 7):
		var edge: int = 12 - maxi(0, absi(z) - 3)
		for x: int in range(edge + 1, 13):
			_grid.set_point_solid(Vector2i(x, z))
			_grid.set_point_solid(Vector2i(-x, z))
	_grid.fill_solid_region(Rect2i(-12, -6, 25, 2))
	for x: int in range(-8, 9, 4):
		prop(preload("res://assets/images/ship/rail.png"), Vector2(x, 6.35 - absf(x) * 0.065), 1.41)
	for side: int in [-1, 1]:
		for z: int in range(-5, 6, 2):
			var rail: Sprite3D = prop(preload("res://assets/images/ship/rail.png"), Vector2(side * (12.45 - maxi(0, absi(z)-3)), z), 1.1)
			rail.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			rail.rotation.y = side * (PI / 2 + signi(z) * (0.78 if absi(z) > 3 else 0.0))
			rail.scale.x = 0.92 if absi(z) > 3 else 0.65


func build(extent: Vector2i, wall: Texture2D = null, stock: Texture2D = null, floor_art: Texture2D = FLOOR) -> void:
	_grid_setup(extent)
	var ground: PlaneMesh = PlaneMesh.new()
	ground.size = _extent * 2 + Vector2(70, 56)
	_grounding.light.indoors = wall != null
	if wall == null:
		ground.material = _grounding.light.surface(null, Color("70aa38"))
	else:
		ground.material = _grounding.light.surface(floor_art, Color.WHITE, Vector2(9, 14))
	var floor_mesh: MeshInstance3D = MeshInstance3D.new()
	floor_mesh.mesh = ground
	world.add_child(floor_mesh)
	if wall == null:
		for x: int in range(-extent.x - 12, extent.x + 14, 3):
			for side: int in [-1, 1]:
				prop(PINE, Vector2(x, side * (extent.y + 3 + sin(x))), 5.2 + sin(x))
		for y: int in range(-extent.y, extent.y + 1, 3):
			for side: int in [-1, 1]:
				prop(PINE, Vector2(side * (extent.x + 3), y), 5 + cos(y))
	else:
		if stock == null:
			_wall(wall, Vector2(0, -extent.y - 1), extent.x * 2 + 2, 0)
			for side: int in [-1, 1]:
				_wall(wall, Vector2(side * (extent.x + 1), 0), extent.y * 2 + 2, -side * PI / 2)
			var door: Sprite3D = add_place(Place.DOOR, preload("res://assets/images/ship/cabin.png"), Vector2(0, -extent.y), 4.1)
			door.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		else:
			_room(wall, stock)


func prop(art: Texture2D, point: Vector2, height: float, lift: float = 0.0) -> Sprite3D:
	var sprite: Sprite3D = Sprite3D.new()
	sprite.texture = art
	sprite.position = Vector3(point.x, lift, point.y)
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.pixel_size = height / art.get_height()
	world.add_child(sprite)
	if lift == 0:
		var casts: bool = height > 0.65 and art != preload("res://assets/images/ship/rail.png")
		_grounding.place(sprite, GroundedSprite.Shadow.FIXED if casts else GroundedSprite.Shadow.NONE)
	else:
		sprite.offset.y = art.get_height() * 0.5
	return sprite


func tree(art: Texture2D, point: Vector2) -> void:
	_decor.append(prop(art, point, 4.1))
	_grid.set_point_solid(Vector2i(point))


func stock_shelf(art: Texture2D, point: Vector2, height: float, lift: float, front: bool) -> void:
	var item: Sprite3D = prop(art, point, height, lift)
	item.render_priority = 2 if front else 1
	_grounding.light.paint(item)
	_shelf_stock.append(item)


func mat(art: Texture2D, point: Vector2, dimensions: Vector2, tint: Color = Color.WHITE) -> void:
	var sprite: Sprite3D = prop(art, point, dimensions.y, 0.03)
	sprite.offset = Vector2.ZERO
	sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sprite.rotation.x = -PI * 0.5
	sprite.scale.x = dimensions.x / (art.get_width() * sprite.pixel_size)
	sprite.modulate = tint
	sprite.render_priority = -3 if art == IslandScenery.SOIL else -2


func add_place(place: Place, art: Texture2D, point: Vector2, height: float, lift: float = 0) -> Sprite3D:
	places[place] = point
	if place not in [Place.COUNTER, Place.METALS, Place.INGOTS]:
		_pins[point] = art
	var sprite: Sprite3D = prop(art, point, height, lift)
	_objects[place] = sprite
	if height > 3:
		_decor.append(sprite)
	var width: float = art.get_width() * sprite.pixel_size
	var glint: Sprite3D = Sprite3D.new()
	glint.texture = GLINT
	glint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	glint.pixel_size = 0.43 / GLINT.get_width()
	glint.position = sprite.position
	glint.offset = Vector2(width * 0.30, minf(height * 0.73, 1.65 if place == Place.DOOR else 2.8)) / glint.pixel_size
	glint.render_priority = 1
	world.add_child(glint)
	_glints[place] = glint
	for x: int in range(-floori(width * 0.36), floori(width * 0.36) + 1):
		_grid.set_point_solid(Vector2i(point) + Vector2i(x, 0))
	return sprite


func hang_lamp(point: Vector2, height: float, radius: float, suspended: bool = true) -> void:
	_grounding.light.source(GroundedSprite.WalkLight.Source.LAMP, point, radius, 0.88)
	var lamp: Sprite3D = prop(GroundedSprite.WalkLight.LANTERN, point, 1.0, height)
	if not suspended:
		return
	var cord: MeshInstance3D = MeshInstance3D.new()
	var thread: BoxMesh = BoxMesh.new()
	thread.size = Vector3(0.048, 8, 0.048)
	thread.material = _grounding.light.surface(null, Color("371b26"))
	cord.mesh = thread
	cord.position = lamp.position + camera.basis.y * 0.92 + Vector3.UP * 4
	world.add_child(cord)


func enter(start: Vector2) -> void:
	if places.has(Place.FIRE):
		_grounding.light.source(GroundedSprite.WalkLight.Source.LAMP, places[Place.FIRE], 6.0, 0.88)
	elif places.has(Place.HEARTH):
		_grounding.light.source(GroundedSprite.WalkLight.Source.FORGE, places[Place.HEARTH], 9.5, 1.42)
	for node: Node in world.get_children():
		var sprite: Sprite3D = node as Sprite3D
		if sprite != null and sprite.texture != GroundedSprite.SHADE and sprite.texture != GLINT:
			_grounding.light.paint(sprite)
	_grounding.light.update()
	arrive(start)


func arrive(start: Vector2) -> void:
	_route.clear()
	_target = Place.NONE
	location = start
	feet.position = Vector3(start.x, 0, start.y)
	camera.position = feet.position + CAMERA_OFFSET
	compass.show_places(_pins, _extent.x * 3.1)
	compass.track(location, 0)
	resume()


func frame_dialog(active: bool) -> void:
	compass.visible = not active
	camera.v_offset = (1.05 if places.has(Place.HELM) else 0.0) - (2.1 if active else 0.0)


func set_pin(place: Place, art: Texture2D) -> void:
	_pins[places[place]] = art
	compass.show_places(_pins, _extent.x * 3.1)


func resume() -> void:
	var companion: SkillData = PD.player.skill_slot("pet").skill
	panda.set_companion(companion.pet if companion != null else null)
	show()


func say(place: Place, text: String) -> void:
	_speaker = place
	_remaining = 4.0
	line.text = text
	bubble.show()
	var sprite: Sprite3D = _objects[place]
	var nod: Tween = create_tween()
	nod.tween_property(sprite, "scale", Vector3.ONE * 1.1, 0.14)
	nod.tween_property(sprite, "scale", Vector3.ONE, 0.2)
	AM.play_ui_sfx(Constants.Sfx.CONFIRM)


func strike(place: Place) -> void:
	var hammer: Sprite3D = _objects[place]
	panda.rig.strike()
	var swing: Tween = create_tween()
	swing.tween_property(hammer, "rotation:z", -1.05, 0.17).set_trans(Tween.TRANS_QUAD)
	swing.tween_callback(AM.play_ui_sfx.bind(Constants.Sfx.HIT))
	swing.tween_property(hammer, "rotation:z", 0.0, 0.24)


func screen_point(place: Place, fraction: float = 0.5) -> Vector2:
	var sprite: Sprite3D = _objects[place]
	return camera.unproject_position(sprite.position + camera.global_basis.y * sprite.texture.get_height() * sprite.pixel_size * fraction)

# --- Private ---

func _grid_setup(extent: Vector2i) -> void:
	_extent = extent
	_grid.region = Rect2i(-extent, extent * 2 + Vector2i.ONE)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()

func _room(wall: Texture2D, stock: Texture2D) -> void:
	var edge: Vector2 = _extent + Vector2.ONE
	for i: int in range(-1, 2):
		_wall(wall, Vector2(i * edge.x * 2 / 3, -edge.y), edge.x * 2 / 3, 0)
	var door: Sprite3D = add_place(Place.DOOR, preload("res://assets/images/workshop/door.png"), Vector2(0, -_extent.y), 4.1)
	door.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	for side: int in [-1, 1]:
		for i: int in [-1, 1]:
			_wall(wall, Vector2(side * edge.x, i * edge.y / 2), edge.y, -side * PI / 2)
		for x: int in [5, 12]:
			var rack: Sprite3D = prop(stock, Vector2(side * x, -10), 3.25)
			rack.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			rack.flip_h = side < 0
			_grid.fill_solid_region(Rect2i(side * x - 3, -10, 7, 1))
		for y: int in [-5, 1, 7]:
			var x: int = side * 14
			prop(preload("res://assets/images/workshop/crate.png"), Vector2(x, y), 1.7)
			prop(preload("res://assets/images/workshop/cask.png"), Vector2(x - side, y + 1), 1.45)
			_grid.fill_solid_region(Rect2i(mini(x, x - side), y, 2, 2))
		for x: int in [5, 9]:
			prop(preload("res://assets/images/workshop/cask.png"), Vector2(side * x, 8), 1.6)
			_grid.set_point_solid(Vector2i(side * x, 8))
		_wall(wall, Vector2(side * edge.x / 2, edge.y), edge.x, PI, 0.75)


func _wall(art: Texture2D, point: Vector2, width: float, yaw: float, height: float = 6.0) -> void:
	var block: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(width, height, 0.8)
	box.material = _grounding.light.surface(null, Color("5c2d27"))
	block.mesh = box
	block.position = Vector3(point.x, height * 0.5, point.y)
	block.rotation.y = yaw
	world.add_child(block)
	var panel: Sprite3D = Sprite3D.new()
	panel.texture = art
	panel.pixel_size = height / art.get_height()
	panel.scale.x = width / (art.get_width() * panel.pixel_size)
	panel.position.z = 0.405
	panel.transparent = false
	panel.render_priority = -4
	block.add_child(panel)
	_grounding.light.paint(panel)


func _at(point: Vector2) -> Place:
	var nearest: Place = Place.NONE
	var depth: float = -INF
	for place: Place in places:
		var sprite: Sprite3D = _objects[place]
		if camera.is_position_behind(sprite.position) or sprite.position.z < depth:
			continue
		var center: Vector2 = screen_point(place)
		var half: Vector2 = sprite.texture.get_size() * (center.y - screen_point(place, 1).y) / sprite.texture.get_height()
		if Rect2(center - half, half * 2).has_point(point):
			depth = sprite.position.z
			nearest = place
	return nearest


func _near(point: Vector2, distance: float) -> Place:
	var result: Place = Place.NONE
	for place: Place in places:
		var gap: float = point.distance_to(places[place])
		if gap < distance:
			result = place
			distance = gap
	return result


func _go(point: Vector2, place: Place) -> void:
	var goal: Vector2 = point.clamp(-_extent, _extent).round()
	if place != Place.NONE:
		goal += Vector2(1 if location.x > goal.x else -1, 2)
		if _grid.is_point_solid(Vector2i(goal)):
			goal.x = point.x
	_route = _grid.get_point_path(Vector2i(location.round()), Vector2i(goal), true)
	_target = place if not _route.is_empty() and _route[-1] == goal else Place.NONE


func _run(value: bool) -> void:
	if _running == value:
		return
	_running = value
	panda.rig.set_running(value)
	if panda.companion != null:
		panda.companion.set_running(value)
