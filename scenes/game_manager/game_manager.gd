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
signal combo_changed(combo: int)
signal star_count_changed(star_count: int)
signal item_equiped(item: Item)
signal item_bought(item: Item)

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

#endregion

#region Shop

func buy_item(item: Item):
	Logger.debug(logger_name, "Buying item: %s" % item.id)

	if is_item_bought(item):
		Logger.warn(logger_name, "Item already bought: %s" % item.id)
		return

	if !is_enough_stars_to_buy_item(item):
		Logger.warn(logger_name, "Not enough stars to buy item: %s" % item.id)
		return
	
	game_data.bought_items[item.id] = true
	item_bought.emit(item)
	add_to_star_count(-item.price)
	Logger.info(logger_name, "Item bought: %s" % item.id)

	equip_item(item)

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

func equip_item(item: Item):
	game_data.hand_item = item
	item_equiped.emit(item)
	Logger.info(logger_name, "Equipped item: %s" % item.name)


func is_equiped_item(item: Item) -> bool:
	if game_data.hand_item and game_data.hand_item.id == item.id:
		return true

	return false

#endregion

# Handlers

func handle_animal_selected(_sheep: Sheep):
	var is_correct: bool = _sheep.syllable.id == current_syllable.id
	var audio_to_play := correct_sound if is_correct else incorect_sound

	if !is_correct:
		_set_combo(0)
	else:
		_set_combo(current_combo + 1)
		GM.add_to_star_count(get_combo_modifier())
		_sheep.wait_for_pickup()

	audio_to_play.play()
	syllablies_data.update_syllable_stats(current_syllable.id, is_correct)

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

func _set_combo(combo: int):
	current_combo = combo
	combo_changed.emit(current_combo)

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

func get_combo_aura_color() -> Color:
	if current_combo > 15:
		return Color.PURPLE

	if current_combo > 12:
		return Color.RED

	if current_combo > 9:
		return Color.GOLD

	if current_combo > 6:
		return Color.AQUA
		
	if current_combo > 3:
		return Color.GREEN

	return Color.WHITE

func has_aura() -> bool:
	return current_combo > 3

func get_combo_modifier() -> int:
	if current_combo > 15:
		return 6

	if current_combo > 12:
		return 5

	if current_combo > 9:
		return 4

	if current_combo > 6:
		return 3

	if current_combo > 3:
		return 2

	return 1

func _spawn_scene(scene: Node2D):
	scene_spawn_node.add_child(scene)
