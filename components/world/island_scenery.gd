class_name IslandScenery extends Node3D

# --- Constants ---

const PORT: Vector2 = Vector2(IslandGrid.HARBOR)
const MERCHANT: Vector2 = Vector2(IslandGrid.MARKET)
const FORGE: Vector2 = Vector2(IslandGrid.SMITHY)
const CAMP: Vector2 = Vector2(2.6, 8)
const FIRE: Texture2D = preload("res://assets/images/camp/fire.png")
const BUSH: Texture2D = preload("res://assets/images/places/prop_bush.png")
const SKIFF: Texture2D = preload("res://assets/images/workshop/skiff.png")
const SOIL: Texture2D = preload("res://assets/images/places/soil.png")
const GROUND: Dictionary[String, Color] = {
	"forest": Color("70aa38"), "robots": Color("909db6"), "ocean": Color("76c9ce"),
	"space": Color("b887ca"), "necropolis": Color("6d698d"), "district": Color("625450"),
	"lava": Color("3f2035"), "dinosaurs": Color("479b30"), "ice": Color("d3f8ff"),
	"lab": Color("319b8c"), "demon_zoo": Color("81499a"), "computer": Color("3c522c"),
	"forge": Color("935034"), "dunes": Color("eeb35d"), "abyss": Color("46465f"),
	"time_library": Color("6d698d"),
}

# --- State ---

var ship: Sprite3D
var bonfire: Sprite3D
var grid: IslandGrid
var _props: Array[Sprite3D] = []
var _base_alpha: Array[float] = []
var _grounding: GroundedSprite = GroundedSprite.new()

# --- Public ---

func build(zone: ZoneData, grounding: GroundedSprite, campaign: CampaignData) -> void:
	_grounding = grounding
	_props.clear()
	_base_alpha.clear()
	for node: Node in get_children():
		node.queue_free()
	grid = IslandGrid.new()
	grid.generate(zone, campaign.level_state(zone.levels.back().id) == Constants.LevelState.LOCKED)
	_grounding.light.source(GroundedSprite.WalkLight.Source.CAMPFIRE, CAMP, 5.7, 1.15)
	_terrain(zone)
	if grid.locked:
		_build_gate(campaign.defeated_lieutenants(zone))
	bonfire = _stand(FIRE, CAMP, 1.65)
	var pier: Sprite3D = _flat(preload("res://assets/images/workshop/pier.png"), Vector2(0, 10.4), Vector2(2.25, 4.85))
	pier.position.y = 0.06
	pier.render_priority = -2
	_grounding.light.paint(pier)
	ship = _stand(SKIFF if campaign.ship_level > 0 else preload("res://assets/images/ship/wreck.png"), Vector2(-3.1, 12), 3.0)
	var store: Vector2 = MERCHANT + Vector2(-2, -0.9)
	var smith: Vector2 = FORGE + Vector2(1.95, -0.9)
	_stand(GroundedSprite.WalkLight.STORE, store, 3.65)
	_stand(GroundedSprite.WalkLight.SMITH, smith, 4.1)
	_grounding.light.source(GroundedSprite.WalkLight.Source.FORGE, smith, 5.2, 0.94)
	_grounding.light.source(GroundedSprite.WalkLight.Source.LAMP, store + Vector2(0.55,0), 4.7, 0.86)
	if zone.id == "forest":
		_stand(preload("res://assets/images/places/prop_stone.png"), Vector2(-1.85, 11.95), 1.28)


func refresh_ship(campaign: CampaignData) -> void:
	if campaign.ship_level > 0 and ship.texture != SKIFF:
		set_ship_art(SKIFF)


func set_ship_art(art: Texture2D) -> void:
	ship.texture = art
	ship.pixel_size = 3.0 / art.get_height()
	_grounding.place(ship, GroundedSprite.Shadow.NONE)
	_grounding.light.paint(ship)


func can_walk(point: Vector2) -> bool:
	return grid.can_walk(point)


func reveal_walker(camera: Camera3D, feet: Vector3, delta: float) -> void:
	var view: Basis = camera.global_basis.inverse()
	for i: int in _props.size():
		var sprite: Sprite3D = _props[i]
		var offset: Vector3 = view * (sprite.position - feet)
		var size: Vector2 = sprite.texture.get_size() * sprite.pixel_size
		var between: bool = (offset.z > 0 and absf(offset.x) < size.x * 0.5 + 0.55
			and offset.y < 1.8 and offset.y + size.y > 0.1)
		sprite.modulate.a = move_toward(sprite.modulate.a, 0.22 if between else _base_alpha[i], delta * 6.0)

# --- Private ---

func _terrain(zone: ZoneData) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = zone.id.hash()
	var ground: Color = GROUND[zone.id]
	var beach: Color = Color("f5c984")
	var path: Color = Color("e4bc82")
	if zone.id in ["lava", "abyss", "ice"]:
		beach = Color("909db6")
		path = Color("98e7ff") if zone.id == "ice" else Color("6d698d")
	elif zone.id == "dunes":
		path = Color("fff0c1")
	var library: MeshLibrary = MeshLibrary.new()
	var tiles: GridMap = GridMap.new()
	tiles.cell_size = Vector3(1, 0.012, 1)
	tiles.position.y = -0.044
	tiles.cell_center_x = false
	tiles.cell_center_y = false
	tiles.cell_center_z = false
	# Четыре слоя плоских мазков: кромка воды, берег, почва и тропа.
	var layers: Array[Dictionary] = [grid.land, grid.land, grid.land, grid.trails]
	var colors: Array[Color] = [Color("d3f8ff"), beach, ground, path]
	var widths: Array[float] = [3.7, 3.16, 2.32, 2.15]
	for layer: int in layers.size():
		var material: ShaderMaterial = _grounding.light.surface(SOIL, colors[layer])
		for variant: int in 16:
			var id: int = layer * 16 + variant
			var mesh: PlaneMesh = PlaneMesh.new()
			mesh.size = Vector2.ONE * widths[layer] * rng.randf_range(0.94, 1.06)
			mesh.material = material
			library.create_item(id)
			library.set_item_mesh(id, mesh)
			library.set_item_mesh_transform(id, Transform3D(Basis.IDENTITY, Vector3.UP * variant * 0.00055))
	tiles.mesh_library = library
	for layer: int in layers.size():
		for cell: Vector2i in layers[layer]:
			var variant: int = posmod(cell.x, 4) + 4 * posmod(cell.y, 4)
			tiles.set_cell_item(Vector3i(cell.x, layer, cell.y), layer * 16 + variant)
	add_child(tiles)
	var signature: Texture2D = load("res://assets/images/places/prop_%s.png" % zone.id) as Texture2D
	var plants: Array[Texture2D] = [signature]
	if zone.id in ["forest", "dinosaurs"]:
		plants.append(BUSH)
		plants.append(preload("res://assets/images/places/prop_pine.png"))
	for cell: Vector2i in grid.land:
		if abs(cell.x) <= 6 and cell.y >= 0:
			continue
		if grid.paths.has(cell):
			if zone.id in ["forest", "dinosaurs"] and not grid.trails.has(cell) and rng.randf() < 0.085:
				_stand(preload("res://assets/images/places/grass.png"), cell, 0.44)
			continue
		if (cell.x + cell.y) % 2 != 0:
			continue
		var art: Texture2D = plants[rng.randi_range(0, plants.size() - 1)]
		var height: float = rng.randf_range(1.7, 3.5)
		if rng.randf() < 0.36:
			art = preload("res://assets/images/places/prop_stone.png")
			height = rng.randf_range(0.72, 1.35)
		elif art == BUSH:
			height *= 0.4
		var point: Vector2 = Vector2(cell) + Vector2(rng.randf_range(-0.2, 0.2), rng.randf_range(-0.2, 0.2))
		_stand(art, point, height, rng.randf() < 0.5)


func _flat(art: Texture2D, at: Vector2, dimensions: Vector2) -> Sprite3D:
	var sprite: Sprite3D = Sprite3D.new()
	sprite.texture = art
	sprite.position = Vector3(at.x, 0, at.y)
	sprite.rotation.x = -PI * 0.5
	sprite.pixel_size = dimensions.x / art.get_width()
	sprite.scale.y = dimensions.y / (art.get_height() * sprite.pixel_size)
	add_child(sprite)
	return sprite


func _build_gate(keys: int) -> void:
	var door: Sprite3D = _stand(preload("res://assets/images/workshop/door.png"), grid.gate, 4.7)
	for side: int in [-1, 1]:
		_stand(preload("res://assets/images/camp/fence.png"), grid.gate + Vector2(side * 3.2, 0), 2.2)
	for i: int in CampaignData.LIEUTENANTS:
		var badge: Sprite3D = Sprite3D.new()
		badge.texture = preload("res://assets/images/icons/rough/guardian_key.png") if i < keys else preload("res://assets/images/icons/rough/lock.png")
		badge.pixel_size = 0.88 / badge.texture.get_width()
		badge.billboard = door.billboard
		badge.offset = Vector2(i - 1, 2.15) / badge.pixel_size
		badge.render_priority = 3
		door.add_child(badge)


func _stand(art: Texture2D, at: Vector2, height: float, mirrored: bool = false) -> Sprite3D:
	var sprite: Sprite3D = Sprite3D.new()
	sprite.texture = art
	sprite.position = Vector3(at.x, 0, at.y)
	sprite.flip_h = mirrored
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.pixel_size = height / art.get_height()
	add_child(sprite)
	var shadow: GroundedSprite.Shadow = GroundedSprite.Shadow.FIXED if height > 0.5 else GroundedSprite.Shadow.NONE
	if art == SKIFF or art == preload("res://assets/images/ship/wreck.png"):
		shadow = GroundedSprite.Shadow.FOLLOW
	_grounding.place(sprite, shadow)
	_grounding.light.paint(sprite)
	_props.append(sprite)
	_base_alpha.append(sprite.modulate.a)
	return sprite
