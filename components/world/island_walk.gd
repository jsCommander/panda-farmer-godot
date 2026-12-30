class_name IslandWalk extends Node3D

# --- Constants ---

const PORT: Vector2 = IslandScenery.PORT
const REACH: float = 2.15
const Prisoner = preload("res://components/world/prisoner.gd")
const WalkPointer = preload("res://components/world/walk_pointer.gd")
const ARRIVAL_DAYLIGHT: float = GroundedSprite.WalkLight.DAY_SECONDS * 0.25

# --- Signals ---

signal encounter_requested(level: CampaignLevelData)
signal ambushed(level: CampaignLevelData)
signal boarding_requested
signal camp_requested
signal workshop_requested(forge: bool)
signal rescue_requested(index: int)
signal impact
signal greeting_changed(text: String, head: Vector2)
signal action_changed(title: String, at_port: bool)
signal stepped
signal position_updated(location: Vector2, heading: float)

# --- @onready ---

@onready var camera: Camera3D = %Camera
@onready var ocean: MeshInstance3D = %Ocean
@onready var camera_rig: Node3D = %CameraRig
@onready var scenery: IslandScenery = %Scenery
@onready var walker: MapPanda = %Walker
@onready var portrait: SubViewport = %Portrait
@onready var hero: Sprite3D = %Hero
@onready var feet: Node3D = %Feet
@onready var hero_shadow: Sprite3D = %Shadow
@onready var encounters: Node3D = %Encounters
@onready var guide: Sprite3D = %Guide

# --- State ---

var zone: ZoneData
var points: Array[Vector2] = []
var location: Vector2
var heading: float = 0.0
var _path: Array[Vector2] = []
var _pointer: WalkPointer = WalkPointer.new()
var _monsters: Dictionary[int, Sprite3D] = {}
var _grounding: GroundedSprite = GroundedSprite.new()
var _guide_shadow: Sprite3D
var prisoners: Dictionary[int, Prisoner] = {}
var _homes: Array[Vector2] = []
var _running: bool = false
var _clock: float = 0.0
var _stride: float = 0.0
var _near: int = -1
var _approach: bool = false
var _next: int = 0
var _patrols: Array[int] = []
var _travelled: float = 0.0

# --- Lifecycle ---

func _ready() -> void:
	hero.texture = portrait.get_texture()


func _process(delta: float) -> void:
	_clock += delta
	scenery.ship.scale.y = 1.0 + sin(_clock * 2.1) * 0.018
	scenery.bonfire.scale.y = 1.0 + 0.52 * (_grounding.light.update() - 1.0)
	var direction: Vector2 = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	direction += Vector2(int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
		int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W)))
	var distance: float = minf(delta * 5.4, 0.32)
	var old: Vector2 = location
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var steering: bool = _pointer.held(mouse)
	if steering or not direction.is_zero_approx():
		_path.clear()
		_approach = false
		var step: Vector2 = direction.normalized().rotated(-camera_rig.rotation.y) * distance
		if steering:
			step = _pointer.direction(camera, mouse, feet.position) * distance
		if scenery.can_walk(location + Vector2(step.x, 0)):
			location.x += step.x
		if scenery.can_walk(location + Vector2(0, step.y)):
			location.y += step.y
	elif not _path.is_empty():
		location = location.move_toward(_path.front(), distance)
		if location.is_equal_approx(_path.front()):
			_path.pop_front()
	_set_running(old != location)
	if _running:
		var dx: float = (location - old).rotated(camera_rig.rotation.y).x
		if absf(dx) > 0.001:
			hero.flip_h = dx < 0
		_stride += old.distance_to(location)
		_travelled += old.distance_to(location)
		if _stride >= 1.45:
			_stride -= 1.45
			stepped.emit()
		heading = (location - old).angle() + PI * 0.5
	_update_position()
	_grounding.track_companion(hero, walker, true)
	camera_rig.position = camera_rig.position.lerp(feet.position, 1.0 - exp(-delta * 5.0))
	var captive: Prisoner = prisoners.get(_near)
	if captive != null:
		var head: Vector3 = captive.position + camera.global_basis.y * 2.35
		greeting_changed.emit("На помощь!" if captive.guarded else "Я здесь!", camera.unproject_position(head))
	scenery.reveal_walker(camera, feet.position, delta)
	for i: int in _monsters:
		var monster: Sprite3D = _monsters[i]
		var phase: float = _clock * 0.84 + i * 3.7
		if i != points.size() - 1 and i not in prisoners and location.distance_to(points[i]) > 2.8 and not _approach:
			var destination: Vector2 = _homes[i] + Vector2(cos(phase), 0.65 * sin(phase * 2)) * 0.78
			var previous: Vector2 = points[i]
			points[i] = points[i].move_toward(destination, delta * 0.85)
			var horizontal: float = (points[i] - previous).rotated(camera_rig.rotation.y).x
			if absf(horizontal) > delta * 0.12:
				monster.flip_h = horizontal > 0
		monster.position.x = points[i].x
		monster.position.z = points[i].y
		var distance_to_camp: float = location.distance_to(points[i])
		if i in _patrols and _travelled > 4.0 and distance_to_camp < 2.35:
			stop()
			ambushed.emit(zone.levels[i])
			return
		var overlap: bool = distance_to_camp < 3.2 and (
			camera.global_position.distance_squared_to(monster.position) < camera.global_position.distance_squared_to(feet.position)
			and camera.unproject_position(monster.position).distance_to(camera.unproject_position(feet.position)) < 145.0)
		monster.modulate.a = move_toward(monster.modulate.a, 0.28 if overlap else 1.0, delta * 5.0)
	if _approach and _path.is_empty():
		_approach = false
		interact()

# --- Public ---

func enter(island: MapIsland, campaign: CampaignData, level: CampaignLevelData, landed: bool) -> void:
	stop()
	zone = island.zone
	for node: Node in encounters.get_children():
		node.queue_free()
	_monsters.clear()
	_homes.clear()
	_patrols.clear()
	_travelled = 0.0
	points.clear()
	hero_shadow.show()
	_grounding.light = GroundedSprite.WalkLight.new()
	_grounding.refresh_companion()
	_grounding.configure(hero_shadow, hero.pixel_size * GroundedSprite.PANDA_WIDTH)
	_grounding.light.paint(hero)
	var water: StandardMaterial3D = ocean.mesh.surface_get_material(0) as StandardMaterial3D
	ocean.material_override = _grounding.light.surface(water.albedo_texture, Color.WHITE, Vector2(water.uv1_scale.x, water.uv1_scale.y))
	scenery.build(zone, _grounding, campaign)
	points.assign(scenery.grid.homes)
	_homes.assign(points)
	prisoners.clear()
	_next = -1
	for i: int in zone.levels.size():
		var state: Constants.LevelState = campaign.level_state(zone.levels[i].id)
		if i >= CampaignData.LIEUTENANTS and i < zone.levels.size() - 1 and state == Constants.LevelState.UNLOCKED:
			_patrols.append(i)
		if state == Constants.LevelState.UNLOCKED and _next < 0:
			_next = i
		if state == Constants.LevelState.UNLOCKED:
			_spawn(i)
		var trainer: bool = zone.levels[i].id == CampaignData.TRAINER_GUARD
		if (trainer and not campaign.trainer_rescued) or (zone.id == "forest" and i in [0, 2] and not campaign.rescued(i == 2)):
			var prison: Prisoner = Prisoner.new()
			encounters.add_child(prison)
			prison.position = Vector3(points[i].x - 0.45, 0, points[i].y - 1.55)
			var portrait: Texture2D = Prisoner.TRAINER if trainer else (Prisoner.SMITH if i == 2 else Prisoner.MERCHANT)
			prison.setup(portrait, zone.levels[i].opponent(i).texture, _grounding, camera, i not in _monsters)
			prisoners[i] = prison
	location = PORT if landed else _approach_point(zone.levels.find(level))
	hero.flip_h = not landed and location.x < 0
	_near = -2
	_update_position()
	camera_rig.position = feet.position
	_grounding.light.update()


func stop() -> void:
	_pointer.cancel()
	_path.clear()
	_approach = false
	_set_running(false)


func shipwreck() -> void:
	stop()
	set_process(false)
	feet.hide()
	var boat: Sprite3D = scenery.ship
	var berth: Vector3 = boat.position
	scenery.set_ship_art(IslandScenery.SKIFF)
	_grounding.light.update(ARRIVAL_DAYLIGHT)
	boat.position += Vector3(-8, 0, 5)
	camera_rig.position = boat.position + Vector3(2, 0, -0.8)
	var arrival: Tween = create_tween().set_ignore_time_scale(true)
	arrival.tween_property(boat, "position", berth, 2.25)
	arrival.parallel().tween_property(camera_rig, "position", berth + Vector3(1, 0, -0.6), 2.25)
	arrival.tween_callback(impact.emit)
	arrival.tween_callback(scenery.set_ship_art.bind(preload("res://assets/images/ship/wreck.png")))
	arrival.tween_callback(_grounding.light.update.bind(ARRIVAL_DAYLIGHT))
	arrival.tween_property(camera, "h_offset", 0.24, 0.06)
	arrival.parallel().tween_property(boat, "rotation:z", -0.21, 0.09)
	arrival.tween_property(camera, "h_offset", -0.13, 0.07)
	arrival.tween_property(camera, "h_offset", 0.0, 0.1)
	arrival.parallel().tween_property(boat, "rotation:z", 0.0, 0.55).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	arrival.tween_interval(0.55)
	await arrival.finished
	feet.show()
	camera_rig.position = feet.position


func meet_guide() -> void:
	guide.texture = zone.guide
	guide.pixel_size = 1.38 / maxf(zone.guide.get_width(), zone.guide.get_height())
	_guide_shadow = _grounding.place(guide, GroundedSprite.Shadow.FOLLOW, _guide_shadow)
	_grounding.light.paint(guide)
	_grounding.light.update()
	guide.show()
	var spot: Vector3 = feet.position + camera.global_basis.x * 1.7
	var arrival: Tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	arrival.tween_property(guide, "position", spot, 0.52).from(spot + camera.global_basis.x * 3.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	arrival.parallel().tween_property(guide, "rotation:z", 0.0, 0.52).from(0.35)


func panda_head() -> Vector2:
	return camera.unproject_position(feet.position + camera.global_basis.y * 1.95)


func interact() -> void:
	stop()
	if _near in prisoners and not prisoners[_near].guarded:
		rescue_requested.emit(_near)
	elif _near == points.size():
		boarding_requested.emit()
	elif _near == points.size() + 3:
		camp_requested.emit()
	elif _near > points.size():
		workshop_requested.emit(_near == points.size() + 2)
	elif _near >= 0:
		encounter_requested.emit(zone.levels[_near])


func send_aboard(index: int) -> void:
	prisoners[index].depart()
	prisoners.erase(index)
	_near = -2
	_update_position()


func go_to_port() -> void:
	_walk_to(PORT, false)


func approach_camp() -> void:
	if location.distance_to(PORT) < REACH:
		boarding_requested.emit()
	else:
		_walk_to(PORT, true)


func approach_shop(forge: bool) -> void:
	var target: Vector2 = IslandScenery.FORGE if forge else IslandScenery.MERCHANT
	_walk_to(target + Vector2(-signf(target.x) * 0.8, 1.6), true)


func board() -> void:
	stop()
	set_process(false)
	hero_shadow.hide()
	_grounding.track_companion(hero, walker, false)
	hero.flip_h = true
	var deck: Vector3 = scenery.ship.position + camera.global_basis * Vector3(1.02, 1.32, 0.15)
	var jump: Tween = create_tween().set_trans(Tween.TRANS_SINE)
	jump.tween_property(feet, "position", feet.position.lerp(deck, 0.5) + Vector3.UP, 0.22).set_ease(Tween.EASE_OUT)
	jump.tween_property(feet, "position", deck, 0.19).set_ease(Tween.EASE_IN)
	jump.tween_interval(0.28)
	await jump.finished


func go_to_next() -> void:
	if _next >= 0:
		visit(_next)
	else:
		go_to_port()


func approach_encounter(index: int) -> void:
	_walk_to(_approach_point(index), false)


func visit(index: int) -> void:
	if index in _monsters or index in prisoners:
		_walk_to(_approach_point(index), index in _monsters)


func navigate(point: Vector2) -> void:
	if point.distance_to(PORT) < 1.9:
		go_to_port()
	elif point.distance_to(IslandScenery.MERCHANT) < 2.15:
		approach_shop(false)
	elif point.distance_to(IslandScenery.FORGE) < 2.15:
		approach_shop(true)
	elif point.distance_to(IslandScenery.CAMP) < 2.15:
		approach_camp()
	else:
		for i: int in points.size():
			if (i in _monsters or i in prisoners) and point.distance_to(points[i]) < 1.8:
				visit(i)
				return
		if scenery.can_walk(point):
			_walk_to(point, false)


func tap(screen: Vector2) -> void:
	_pointer.press(screen)
	var ray: Vector3 = camera.project_ray_normal(screen)
	var origin: Vector3 = camera.project_ray_origin(screen)
	if ray.y >= 0:
		return
	var hit: Vector3 = origin - ray * (origin.y / ray.y)
	var point: Vector2 = Vector2(hit.x, hit.z)
	if scenery.grid.locked:
		for i: int in CampaignData.LIEUTENANTS:
			if i in _monsters:
				var key: Vector3 = _monsters[i].position + camera.global_basis.y * 2.08
				if not camera.is_position_behind(key) and camera.unproject_position(key).distance_to(screen) < 56:
					visit(i)
					return
	for i: int in prisoners:
		var center: Vector3 = prisoners[i].position + camera.global_basis.y * 1.1
		if not camera.is_position_behind(center) and camera.unproject_position(center).distance_to(screen) < 145:
			_walk_to(_approach_point(i), true)
			return
	if camera.unproject_position(scenery.bonfire.position + camera.global_basis.y * 0.8).distance_to(screen) < 100:
		approach_camp()
		return
	for target: Vector2 in [IslandScenery.MERCHANT, IslandScenery.FORGE]:
		var house: Vector3 = Vector3(target.x + signf(target.x) * 2, 0, target.y - 0.9)
		if point.distance_to(target) < 1.12 or camera.unproject_position(Vector3(target.x, 1.2, target.y)).distance_to(screen) < 115 \
				or camera.unproject_position(house + camera.global_basis.y * 1.8).distance_to(screen) < 192:
			approach_shop(target == IslandScenery.FORGE)
			return
	if point.distance_to(PORT) < 1.45 or camera.unproject_position(scenery.ship.position + camera.global_basis.y * 1.45).distance_to(screen) < 185:
		_walk_to(PORT, true)
		return
	for i: int in _monsters:
		var target: Vector3 = _monsters[i].position
		var boss: bool = i == points.size() - 1
		var center: Vector3 = target + camera.global_basis.y * (2.4 if boss else 1.0)
		if _monsters[i].visible and not camera.is_position_behind(target) and (point.distance_to(points[i]) < 1.0 or
				camera.unproject_position(center).distance_to(screen) < (205 if boss else 92)):
			visit(i)
			return
	if scenery.can_walk(point):
		_walk_to(point, false)

# --- Private ---

func _approach_point(index: int) -> Vector2:
	var point: Vector2 = points[index]
	var side: float = -1.0 if point.x > 0 else 1.0
	return point + Vector2(side * 1.38, 0.9)


func _walk_to(point: Vector2, activate: bool) -> void:
	_path = scenery.grid.route(location, point)
	_approach = activate and not _path.is_empty()


func _set_running(value: bool) -> void:
	if _running == value:
		return
	_running = value
	walker.rig.set_running(value)
	if walker.companion != null:
		walker.companion.set_running(value)


func _update_position() -> void:
	position_updated.emit(location, heading)
	feet.position = Vector3(location.x, 0.13 if location.y >= 7 and absf(location.x) < 1.1 else 0.0, location.y)
	var index: int = points.size() if location.distance_to(PORT) < REACH else -1
	var nearest: float = REACH
	if location.distance_to(IslandScenery.CAMP) < nearest:
		nearest = location.distance_to(IslandScenery.CAMP)
		index = points.size() + 3
	for target: Vector2 in [IslandScenery.MERCHANT, IslandScenery.FORGE]:
		if location.distance_to(target) < nearest:
			nearest = location.distance_to(target)
			index = points.size() + (1 if target == IslandScenery.MERCHANT else 2)
	for i: int in points.size():
		if (i in _monsters or i in prisoners) and location.distance_to(points[i]) < nearest:
			nearest = location.distance_to(points[i])
			index = i
	if index == _near:
		return
	_near = index
	greeting_changed.emit("", Vector2.ZERO)
	if index in prisoners:
		action_changed.emit("К стражам" if prisoners[index].guarded else "Открыть клетку", false)
	elif index in _monsters:
		action_changed.emit("В бой", false)
	elif index == points.size():
		action_changed.emit("На корабль", true)
	else:
		action_changed.emit("", false)


func _spawn(index: int) -> void:
	var level: CampaignLevelData = zone.levels[index]
	var point: Vector2 = points[index]
	var enemy: EnemyData = level.opponent(index)
	var monster: Sprite3D = Sprite3D.new()
	monster.texture = enemy.texture
	monster.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	monster.position = Vector3(point.x, 0, point.y)
	var boss: bool = index == zone.levels.size() - 1
	var height: float = 5.2 if boss else 1.55
	monster.pixel_size = height / maxi(monster.texture.get_height(), monster.texture.get_width())
	encounters.add_child(monster)
	_monsters[index] = monster
	_grounding.place(monster, GroundedSprite.Shadow.FOLLOW)
	_grounding.light.paint(monster)
	if index < CampaignData.LIEUTENANTS and scenery.grid.locked:
		var key: Sprite3D = Sprite3D.new()
		key.texture = preload("res://assets/images/icons/rough/guardian_key.png")
		key.pixel_size = 0.88 / key.texture.get_width()
		key.billboard = monster.billboard
		key.offset.y = (height + 0.53) / key.pixel_size
		key.render_priority = 3
		monster.add_child(key)
