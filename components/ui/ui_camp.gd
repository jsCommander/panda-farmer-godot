class_name PandaCamp extends Control

# --- Constants ---

const Station = WalkArea.Place
const CAPTAIN: Texture2D = preload("res://assets/images/ship/captain.png")
const WHEEL: Texture2D = preload("res://assets/images/ship/wheel.png")
const CABIN: Texture2D = preload("res://assets/images/ship/cabin.png")
const LOCK: Texture2D = preload("res://assets/images/icons/rough/lock.png")
const BARREL: Texture2D = preload("res://assets/images/workshop/cask.png")
const CHEST: Texture2D = preload("res://assets/images/camp/chest.png")
const AMULET: Texture2D = preload("res://assets/images/camp/amulet.png")
const STAND: Texture2D = preload("res://assets/images/camp/stand.png")
const FENCE: Texture2D = preload("res://assets/images/camp/fence.png")

# --- Signals ---

signal opened(station: WalkArea.Place)

# --- @onready ---

@onready var area: WalkArea = %Area
@onready var cabin: WalkArea = %Cabin
@onready var panda: MapPanda = area.panda

# --- State ---

var seated: bool = false
var _locks: Dictionary[WalkArea.Place, Sprite3D] = {}
var _crew: Dictionary[WalkArea.Place, Sprite3D] = {}

# --- Lifecycle ---

func _ready() -> void:
	area.build_deck()
	area.reached.connect(_on_reached)
	area.departed.connect(_on_departed)
	var stern: Sprite3D = area.prop(preload("res://assets/images/ship/stern.png"), Vector2(0, -5.35), 5.4, 0.01)
	stern.render_priority = -2
	var mast: Sprite3D = area.prop(preload("res://assets/images/ship/rigging.png"), Vector2(-4.3, -5.7), 7.75, 0.01)
	mast.render_priority = -3
	area.add_place(Station.CABIN, CABIN, Vector2(0, -5), 3.65, 0.01)
	area.add_place(Station.CAPTAIN, CAPTAIN, Vector2(1.7, -1), 2.55)
	area.add_place(Station.HELM, WHEEL, Vector2(-1.5, -1), 2.55)
	_berth(Station.MERCHANT, -7, preload("res://assets/images/places/hustler.png"))
	_berth(Station.SMITH, 7, preload("res://assets/images/places/grump.png"))
	area.prop(BARREL, Vector2(-6, 1.85), 1.65)
	area.add_place(Station.FIRE, GroundedSprite.WalkLight.LANTERN, Vector2(-5.55, 2), 1.08, 1.48)
	area.add_place(Station.PETS, FENCE, Vector2(7, 3), 1.5)
	area.prop(FENCE, Vector2(7, 0), 1.35)
	area.prop(preload("res://assets/images/pets/forest/form_1.png"), Vector2(7, 1.7), 1.72)
	for side: int in [-1, 1]:
		area.hang_lamp(Vector2(side * 4.9, -4.7), 2.5, 4.5, false)
		area.prop(BARREL, Vector2(side * 10, -2), 1.45)
		area.prop(preload("res://assets/images/workshop/crate.png"), Vector2(side * 10, -3.2), 1.95)
	area.enter(Vector2(0, 3))
	_build_cabin()
	refresh_crew()

# --- Handlers ---

func _on_departed() -> void:
	if seated:
		seated = false
		panda.rig.set_seated(false)


func _on_reached(station: WalkArea.Place) -> void:
	match station:
		Station.FIRE:
			seated = not seated
			panda.rig.set_seated(seated)
			area.AM.play_ui_sfx(Constants.Sfx.CONFIRM)
		Station.CABIN:
			enter_cabin()
		Station.DOOR:
			enter_deck()
		Station.ORE:
			opened.emit(Station.RECIPES)
		Station.SMITH, Station.MERCHANT:
			if _locks[station].visible:
				area.say(station, _locked_message(station))
			else:
				opened.emit(station)
		_:
			area.AM.play_ui_sfx(Constants.Sfx.MAGIC if station == Station.MAGIC else Constants.Sfx.MENU_OPEN)
			opened.emit(station)

# --- Public ---

func resume() -> void:
	show()
	if cabin.visible:
		cabin.resume()
	else:
		area.resume()


func enter_cabin() -> void:
	area.hide()
	cabin.arrive(Vector2(0, 2))


func enter_deck() -> void:
	cabin.hide()
	area.arrive(Vector2(0, 3))


func refresh_crew() -> void:
	for station: WalkArea.Place in _crew:
		var onboard: bool = area.PD.campaign.aboard(station == Station.SMITH)
		_crew[station].visible = onboard
		_locks[station].visible = not onboard
		area.set_pin(station, _crew[station].texture if onboard else LOCK)

# --- Private ---

func _build_cabin() -> void:
	cabin.build(Vector2i(7, 5), preload("res://assets/images/workshop/shopwall.png"))
	cabin.reached.connect(_on_reached)
	cabin.mat(preload("res://assets/images/workshop/runner.png"), Vector2(0, 0), Vector2(4.5, 10))
	cabin.add_place(Station.CHEST, CHEST, Vector2(-4, -1), 2.45)
	cabin.prop(STAND, Vector2(3.5, -1.2), 2.85)
	cabin.add_place(Station.MAGIC, AMULET, Vector2(3.5, -1), 2.25, 0.56)
	cabin.prop(preload("res://assets/images/workshop/counter.png"), Vector2(5, 3), 1.28)
	cabin.add_place(Station.RECIPES, preload("res://assets/images/places/recipe.png"), Vector2(5, 3.2), 1.48, 0.83)
	cabin.add_place(Station.ORE, preload("res://assets/images/workshop/ore.png"), Vector2(-5, 3), 1.6)
	for side: int in [-1, 1]:
		cabin.hang_lamp(Vector2(side * 3, -2.7), 3.0, 6.8)
		cabin.prop(BARREL, Vector2(side * 6, -3.9), 1.72)
	cabin.enter(Vector2(0, 2))
	cabin.hide()


func _berth(station: WalkArea.Place, x: int, art: Texture2D) -> void:
	var door: Sprite3D = area.add_place(station, CABIN, Vector2(x, -5), 3.6, 0.01)
	door.modulate = Color("ffc483") if x < 0 else Color("b2c4ee")
	_locks[station] = area.prop(LOCK, Vector2(x, -4.92), 1.04, 0.66)
	_locks[station].render_priority = 2
	_crew[station] = area.prop(art, Vector2(x - signi(x) * 1.45, -4.25), 2.13, 0.01)


func _locked_message(station: WalkArea.Place) -> String:
	var ship: CampaignData = area.PD.campaign
	if ship.ship_level == 0:
		return "Для ремонта нужны доски. Спаси торговца на Лесной тропинке и поговори с капитаном."
	if station == Station.SMITH:
		return "Попроси капитана расширить корабль." if ship.ship_level < 2 else "Сначала освободи кузнеца за кузницей."
	return "Освободи торговца на Лесной тропинке."
