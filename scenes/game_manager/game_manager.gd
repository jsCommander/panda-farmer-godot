extends Node

class_name GameManager

const logger_name := "GameManager"

@export var state: GameState: get = _get_game_state, set = _set_game_state
@export var scene_offset_x: float = 2500.0
@export var move_speed: float = 600
@export var cart_capacity: int = 5

@onready var incorect_sound: AudioStreamPlayer = $IncorrectSound
@onready var correct_sound: AudioStreamPlayer = $CorrectSound
@onready var syllable_sound: AudioStreamPlayer = $SyllableSound

const animals_selection_packed_scene: PackedScene = preload("res://scenes/zones/animals_selection_zone/animals_selection_zone.tscn")
const animals_unload_packed_scene: PackedScene = preload("res://scenes/zones/animals_unload_zone/animals_unload_zone.tscn")
const shop_packed_scene: PackedScene = preload("res://scenes/zones/shop_zone/shop_zone.tscn")
const shop_items: ShopItems = preload("res://resources/shop_items.tres")

enum GameState {
	UNINITIALIZED,
	GO_TO_ANIMALS_SELECTION,
	ANIMALS_SELECTION,
	GO_TO_ANIMALS_UNLOAD,
	ANIMALS_UNLOAD,
	GO_TO_SHOP,
	SHOP
}

var panda: Panda
var scene_spawn_node: Node2D
var animals_selection_round_count: int = 0
var current_syllable: Syllable
var current_state: GameState = GameState.UNINITIALIZED

var game_data: GameData
var syllablies_data: SyllabliesData

var current_combo: int = 0

#region Signals

signal game_state_changed(new_state: GameState)
signal star_count_changed(star_count: int)
signal equiped_items_changed(items: Dictionary)
signal item_bought(item: Item)
signal progress_changed(percent: int)

#endregion

func _ready():
	_load_game()

func initialize(_panda: Panda, _scene_spawn_node: Node2D):
	Logger.info(logger_name, "starting initialization...")
	self.panda = _panda
	self.scene_spawn_node = _scene_spawn_node
	$MainSoundtrack.play()

	_set_game_state(GameState.GO_TO_ANIMALS_SELECTION)
	Logger.info(logger_name, "initialization completed")

func can_select_animals() -> bool:
	return current_state == GameState.ANIMALS_SELECTION

#region GameData

func add_to_star_count(count: int):
	Logger.debug(logger_name, "Adding to star count: %s" % count)
	game_data.star_count += count
	star_count_changed.emit(game_data.star_count)

func get_current_progress() -> int:
	return syllablies_data.current_progress

#endregion

#region Shop

func get_all_items() -> Array[Item]:
	return shop_items.get_items()

func get_item(id: String) -> Item:
	return shop_items.get_item(id)

func buy_item(item: Item) -> bool:
	Logger.debug(logger_name, "Buying item: %s" % item.id)

	if is_item_bought(item):
		Logger.warn(logger_name, "Item already bought: %s" % item.id)
		return false

	if !is_enough_stars_to_buy_item(item):
		Logger.warn(logger_name, "Not enough stars to buy item: %s" % item.id)
		return false
	
	game_data.bought_items[item.id] = true
	item_bought.emit(item)
	add_to_star_count(-item.price)
	Logger.info(logger_name, "Item bought: %s" % item.id)

	equip_item(item.id)

	return true

func is_enough_stars_to_buy_item(item: Item) -> bool:
	return game_data.star_count >= item.price

func can_buy_item(item: Item) -> bool:
	if is_item_bought(item):
		return false

	return game_data.star_count >= item.price

func is_item_bought(item: Item) -> bool:
	return game_data.bought_items.has(item.id)

#endregion

#region Items

func get_equipped_items() -> Array[Item]:
	var items: Array[Item] = []

	for item_id in game_data.equipped_items.values():
		items.append(get_item(item_id))

	return items

func equip_item(id: String):
	var item: Item = get_item(id)
	game_data.equipped_items[item.type] = item.id
	equiped_items_changed.emit(get_equipped_items())
	Logger.info(logger_name, "Equipped item: %s" % item.id)
	_save_game()

func is_equiped_item(item: Item) -> bool:
	if !game_data.equipped_items.has(item.type):
		return false

	var equiped_item: Item = get_item(game_data.equipped_items[item.type])

	if equiped_item and equiped_item.id == item.id:
		return true

	return false

#endregion

#region Handlers

func handle_animal_selected(_sheep: Sheep):
	var is_correct: bool = _sheep.syllable.id == current_syllable.id
	var audio_to_play := correct_sound if is_correct else incorect_sound

	if is_correct:
		GM.add_to_star_count(1)
		_sheep.wait_for_pickup()

	audio_to_play.play()

	syllablies_data.update_syllable_stats(current_syllable.id, is_correct)
	progress_changed.emit(get_current_progress())
	Logger.debug(logger_name, "Progress changed: %s" % get_current_progress())

	_save_game()
	_next_state()

func handle_animal_hit_cart_jump_area(animal: Sheep):
	if animal.is_waiting_to_pickup():
		animal.land_to_cart()

func handle_panda_arrived_to_scene():
	if current_state == GameState.GO_TO_ANIMALS_SELECTION:
		_set_game_state(GameState.ANIMALS_SELECTION)

	if current_state == GameState.GO_TO_ANIMALS_UNLOAD:
		_set_game_state(GameState.ANIMALS_UNLOAD)

func handle_animal_entered_barn(animal: Sheep):
	animal.queue_free()

func handle_panda_arrived_to_shop():
	_set_game_state(GameState.SHOP)

func handle_cart_finished_unloading():
	_next_state()

func handle_animal_unloaded():
	add_to_star_count(1)
	correct_sound.play()

#endregion

#region State

func _next_state():
	if animals_selection_round_count > cart_capacity:
		_set_game_state(GameState.GO_TO_ANIMALS_UNLOAD)
		return

	if current_state == GameState.ANIMALS_UNLOAD:
		_set_game_state(GameState.GO_TO_SHOP)
		return

	_set_game_state(GameState.GO_TO_ANIMALS_SELECTION)

func _setup_animals_selection_scene():
	var animals_selection_zone: AnimalsSelectionZone = animals_selection_packed_scene.instantiate() as AnimalsSelectionZone

	_set_scene_offset(animals_selection_zone)
	_spawn_scene(animals_selection_zone)
	var syllablies: Array[Syllable] = []

	current_syllable = syllablies_data.get_next_syllable()
	syllablies.append(current_syllable)
	syllablies.append(syllablies_data.get_other_syllable(current_syllable))
	syllablies.append(syllablies_data.get_other_syllable(current_syllable))

	animals_selection_zone.spawn_animals(syllablies)

	animals_selection_round_count += 1
	syllable_sound.stream = current_syllable.audio

func _setup_animals_unload_scene():
	var animals_unload_zone: AnimalsUnloadZone = animals_unload_packed_scene.instantiate() as AnimalsUnloadZone

	_set_scene_offset(animals_unload_zone)
	_spawn_scene(animals_unload_zone)

func _setup_shop_scene():
	var shop_zone: ShopZone = shop_packed_scene.instantiate() as ShopZone

	_set_scene_offset(shop_zone)
	_spawn_scene(shop_zone)

func _set_game_state(new_state: GameState):
	# set new state
	if new_state == GameState.GO_TO_ANIMALS_SELECTION:
		_setup_animals_selection_scene()
		panda.run()


	if new_state == GameState.ANIMALS_SELECTION:
		syllable_sound.play()
		panda.wait()


	if new_state == GameState.GO_TO_ANIMALS_UNLOAD:
		animals_selection_round_count = 0
		_setup_animals_unload_scene()
		panda.run()


	if new_state == GameState.ANIMALS_UNLOAD:
		panda.wait()


	if new_state == GameState.GO_TO_SHOP:
		_setup_shop_scene()
		panda.run()


	if new_state == GameState.SHOP:
		panda.wait()


	current_state = new_state
	game_state_changed.emit(new_state)
	Logger.info("GameManager", "game state changed to %s" % Utils.get_enum_key_name(GameState, new_state))

func _get_game_state() -> GameState:
	return current_state

func _set_scene_offset(scene: Node2D):
	scene.position.x = panda.position.x + scene_offset_x

func _save_game():
	GameData.save(game_data)
	SyllabliesData.save(syllablies_data)

func _reset_game_data():
	game_data = GameData.new()
	syllablies_data = SyllabliesData.new()

func _load_game():
	Logger.info("GameManager", "loading game data")
	game_data = GameData.load()
	syllablies_data = SyllabliesData.load()

func _spawn_scene(scene: Node2D):
	scene_spawn_node.add_child(scene)

#endregion

#region Debug

func _process(_delta: float):
	if Input.is_action_just_pressed("debug_1"):
		_go_to_shop()

	if Input.is_action_just_pressed("debug_2"):
		_go_to_shop_rich()

	if Input.is_action_just_pressed("debug_3"):
		_go_to_animals_unload()

	if Input.is_action_just_pressed("debug_4"):
		_reset_game_data()


func _go_to_animals_unload():
	_set_game_state(GameState.GO_TO_ANIMALS_UNLOAD)

func _go_to_shop():
	_set_game_state(GameState.GO_TO_SHOP)

func _go_to_shop_rich():
	add_to_star_count(9999)
	_set_game_state(GameState.GO_TO_SHOP)


#endregion
