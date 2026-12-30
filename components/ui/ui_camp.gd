class_name PandaCamp extends Control

# --- Constants ---

const Station = WalkArea.Place
const CABINS: Dictionary[WalkArea.Place, CampaignData.Cabin] = {
	Station.MERCHANT: CampaignData.Cabin.SHOP,
	Station.SMITH: CampaignData.Cabin.FORGE,
	Station.PETS: CampaignData.Cabin.PETS,
}
const LessonMarker = preload("res://components/ui/ui_lesson_marker.gd")
const CAPTAIN: Texture2D = preload("res://assets/images/ship/captain.png")
const MAP: Texture2D = preload("res://assets/images/icons/rough/map.png")
const CABIN: Texture2D = preload("res://assets/images/ship/cabin.png")
const LOCK: Texture2D = preload("res://assets/images/icons/rough/lock.png")
const BARREL: Texture2D = preload("res://assets/images/workshop/cask.png")
const CHEST: Texture2D = preload("res://assets/images/camp/chest.png")
const AMULET: Texture2D = preload("res://assets/images/camp/amulet.png")
const STAND: Texture2D = preload("res://assets/images/camp/stand.png")
const FENCE: Texture2D = preload("res://assets/images/camp/fence.png")
const TRAINER: Texture2D = IslandWalk.Prisoner.TRAINER

# --- Signals ---

signal opened(station: WalkArea.Place)

# --- @onready ---

@onready var area: WalkArea = %Area
@onready var pet_room: WalkArea = %PetRoom
@onready var marker: LessonMarker = %LessonMarker
@onready var panda: MapPanda = area.panda

# --- State ---

var seated: bool = false
var _breach: Sprite3D
var _locks: Dictionary[WalkArea.Place, Sprite3D] = {}
var _crew: Dictionary[WalkArea.Place, Sprite3D] = {}
var _doors: Dictionary[WalkArea.Place, Sprite3D] = {}

# --- Lifecycle ---

func _ready() -> void:
	area.build_deck()
	area.reached.connect(_on_reached)
	area.departed.connect(_on_departed)
	var stern: Sprite3D = area.prop(preload("res://assets/images/ship/stern.png"), Vector2(0, -5.35), 5.4, 0.01)
	stern.render_priority = -2
	_breach = area.prop(preload("res://assets/images/shipyard/breach.png"), Vector2(0, -5.15), 2.45, 0.12)
	_breach.render_priority = -1
	var mast: Sprite3D = area.prop(preload("res://assets/images/ship/rigging.png"), Vector2(-4.3, -5.7), 7.75, 0.01)
	mast.render_priority = -3
	_berth(Station.PETS, 0, TRAINER)
	area.add_place(Station.CAPTAIN, CAPTAIN, Vector2(2, -1), 2.55)
	area.prop(preload("res://assets/images/workshop/counter.png"), Vector2(-2, -1.1), 1.48)
	area.add_place(Station.HELM, MAP, Vector2(-2, -1), 1.36, 0.97)
	_berth(Station.MERCHANT, -7, preload("res://assets/images/places/hustler.png"))
	_berth(Station.SMITH, 7, preload("res://assets/images/places/grump.png"))
	area.prop(BARREL, Vector2(-8, 1.85), 1.65)
	area.add_place(Station.FIRE, GroundedSprite.WalkLight.LANTERN, Vector2(-7.55, 2), 1.08, 1.48)
	area.add_place(Station.CHEST, CHEST, Vector2(-4, 1), 2.15)
	area.prop(STAND, Vector2(4, 0.8), 2.65)
	area.add_place(Station.MAGIC, AMULET, Vector2(4, 1), 2.1, 0.56)
	if not area.PD.campaign.first_landing:
		area.prop(preload("res://assets/images/workshop/counter.png"), Vector2(8, 2), 1.28)
		area.add_place(Station.RECIPES, preload("res://assets/images/places/recipe.png"), Vector2(8, 2.2), 1.48, 0.83)
		area.add_place(Station.ORE, preload("res://assets/images/workshop/ore.png"), Vector2(-10, 0), 1.6)
	for side: int in [-1, 1]:
		area.hang_lamp(Vector2(side * 4.9, -4.7), 2.5, 4.5, false)
		area.prop(BARREL, Vector2(side * 10, -2), 1.45)
		area.prop(preload("res://assets/images/workshop/crate.png"), Vector2(side * 10, -3.2), 1.95)
	area.enter(Vector2(0, 3))
	_build_pet_room()
	refresh_crew()

# --- Handlers ---

func _on_departed() -> void:
	if seated:
		seated = false
		panda.rig.set_seated(false)


func _on_pet_room_reached(station: WalkArea.Place) -> void:
	opened.emit(station)


func _on_reached(station: WalkArea.Place) -> void:
	match station:
		Station.FIRE:
			seated = not seated
			panda.rig.set_seated(seated)
			area.AM.play_ui_sfx(Constants.Sfx.CONFIRM)
		Station.PETS:
			if not area.PD.campaign.trainer_rescued:
				area.say(station, "Спаси тренера в роще на Фабрике роботов.")
			elif _doors[station].visible:
				area.hide()
				pet_room.arrive(Vector2(0, 2))
			else:
				opened.emit(station)
		Station.ORE:
			opened.emit(Station.RECIPES)
		Station.SMITH, Station.MERCHANT:
			if not area.PD.campaign.aboard(station == Station.SMITH):
				area.say(station, _locked_message(station))
			else:
				opened.emit(station)
		_:
			area.AM.play_ui_sfx(Constants.Sfx.MAGIC if station == Station.MAGIC else Constants.Sfx.MENU_OPEN)
			opened.emit(station)

# --- Public ---

func resume() -> void:
	show()
	if pet_room.visible:
		pet_room.resume()
	else:
		area.resume()


func enter_deck() -> void:
	pet_room.hide()
	area.arrive(area.passage_return(Station.PETS))


func refresh_crew() -> void:
	var ship: CampaignData = area.PD.campaign
	area.expand_deck(ship.ship_level)
	_breach.visible = ship.ship_level == 0
	for station: WalkArea.Place in _crew:
		var rescued: bool = ship.trainer_rescued if station == Station.PETS else ship.rescued(station == Station.SMITH)
		var built: bool = ship.has_cabin(CABINS[station])
		_doors[station].visible = built
		_crew[station].visible = rescued and not built
		_locks[station].visible = built and not rescued
		area.set_passage(station, rescued and built)
		area.set_pin(station, _crew[station].texture if rescued else (LOCK if built else null))

# --- Private ---

func _build_pet_room() -> void:
	pet_room.build(Vector2i(7, 5), preload("res://assets/images/workshop/shopwall.png"))
	pet_room.reached.connect(_on_pet_room_reached)
	pet_room.mat(preload("res://assets/images/camp/pasture.png"), Vector2.ZERO, Vector2(12, 7))
	for side: int in [-1, 1]:
		pet_room.prop(FENCE, Vector2(side * 3.6, -3.7), 1.6)
		pet_room.hang_lamp(Vector2(side * 4.8, -2.7), 3.0, 6.8)
	pet_room.add_place(Station.PETS, TRAINER, Vector2(0, -2), 2.6)
	pet_room.enter(Vector2(0, 2))
	pet_room.hide()


func _berth(station: WalkArea.Place, x: int, art: Texture2D) -> void:
	var door: Sprite3D = area.add_place(station, CABIN, Vector2(x, -5), 3.6, 0.01)
	_doors[station] = door
	if x != 0:
		door.modulate = Color("ffc483") if x < 0 else Color("b2c4ee")
	_locks[station] = area.prop(LOCK, Vector2(x, -4.92), 1.04, 0.66)
	_locks[station].render_priority = 2
	_crew[station] = area.prop(art, Vector2(x, -4.85), 2.3, 0.01)


func _locked_message(station: WalkArea.Place) -> String:
	var ship: CampaignData = area.PD.campaign
	if not ship.rescued(station == Station.SMITH):
		return "Кузнец в клетке на восточном утёсе." if station == Station.SMITH else "Торговец в клетке в западной чаще."
	return "Попроси капитана заделать пробоину. Доски у торговца."
