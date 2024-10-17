extends Node2D

class_name GameManager

const animals_selection_packed_scene: PackedScene = preload("res://scenes/animals_selection/animals_selection.tscn")
const animals_unload_packed_scene: PackedScene = preload("res://scenes/animals_unload/animals_unload.tscn")
const shop_packed_scene: PackedScene = preload("res://scenes/shop/shop.tscn")
const scene_offset := Vector2(2500, 0)

enum GameState {
	GO_TO_ANIMALS_SELECTION,
	ANIMALS_SELECTION,
	GO_TO_ANIMALS_UNLOAD,
	ANIMALS_UNLOAD,
	GO_TO_SHOP,
	SHOP
}

var current_state: GameState = GameState.GO_TO_ANIMALS_SELECTION
var animals_selection_round_count: int = 0

var panda: Panda
var cart: Cart
var current_syllable: Syllable

var incorect_audio := AudioStreamPlayer.new()
var correct_audio := AudioStreamPlayer.new()

var game_data: GameData
var syllablies_data: SyllabliesData

var current_combo: int = 0

signal game_state_changed(new_state: GameState)
signal combo_changed(combo: int)

func _ready():
	_load_game()
	
	incorect_audio.stream = load("res://assets/music/explosion.wav")
	add_child(incorect_audio)

	incorect_audio.volume_db = -20

	correct_audio.stream = load("res://assets/music/powerUp.wav")
	add_child(correct_audio)
	
	Globals.gm = self

func set_panda(_panda: Panda):
	panda = _panda

func set_cart(_cart: Cart):
	cart = _cart

func can_select_animals() -> bool:
	return current_state == GameState.ANIMALS_SELECTION

func handle_animal_selected(_sheep: Sheep):
	var is_correct: bool = _sheep.syllable.id == current_syllable.id
	var audio_to_play := correct_audio if is_correct else incorect_audio

	if !is_correct:
		_set_combo(0)
	else:
		_set_combo(current_combo + 1)
		game_data.add_to_star_count(get_combo_modifier())
		_sheep.wait_for_pickup()

	audio_to_play.play()
	syllablies_data.update_syllable_stats(current_syllable.id, is_correct)

	_save_game()
	_setup_next_scene()

func handle_animal_hit_cart_jump_area(animal: Sheep):
	if animal.is_waiting_to_pickup():
		animal.land_to_cart()

func handle_panda_arrived_to_scene():
	panda.wait()
	cart.wait()

	if current_state == GameState.GO_TO_ANIMALS_SELECTION:
		syllablies_data.play_syllable(current_syllable.id)
		current_state = GameState.ANIMALS_SELECTION

	if current_state == GameState.GO_TO_ANIMALS_UNLOAD:
		current_state = GameState.ANIMALS_UNLOAD
		cart.unload()

func handle_animal_entered_barn(animal: Sheep):
	animal.queue_free()

func handle_panda_arrived_to_shop():
	_set_game_state(GameState.SHOP)
	panda.wait()
	cart.wait()

func handle_cart_finished_unloading():
	_setup_next_scene()

func _setup_next_scene():
	if animals_selection_round_count > Globals.cart_capacity:
		_setup_animals_unload_scene()
		animals_selection_round_count = 0
		return

	if current_state == GameState.ANIMALS_UNLOAD:
		_setup_shop_scene()
		return

	_setup_animals_selection_scene()

func _setup_animals_selection_scene():
	var animals_selection_scene: AnimalsSelectionScene = animals_selection_packed_scene.instantiate() as AnimalsSelectionScene

	_set_scene_offset(animals_selection_scene)
	add_scene_to_scene_tree(animals_selection_scene)
	var syllablies: Array[Syllable] = []

	current_syllable = syllablies_data.get_next_syllable()
	syllablies.append(current_syllable)
	syllablies.append(syllablies_data.get_other_syllable(current_syllable))
	syllablies.append(syllablies_data.get_other_syllable(current_syllable))

	animals_selection_scene.spawn_animals(syllablies)
	
	panda.run()
	cart.run()

	_set_game_state(GameState.GO_TO_ANIMALS_SELECTION)
	animals_selection_round_count += 1

func _setup_animals_unload_scene():
	var animals_unload_scene: AnimalsUnloadScene = animals_unload_packed_scene.instantiate() as AnimalsUnloadScene

	_set_scene_offset(animals_unload_scene)
	add_scene_to_scene_tree(animals_unload_scene)
	
	panda.run()
	cart.run()

	_set_game_state(GameState.GO_TO_ANIMALS_UNLOAD)

func _setup_shop_scene():
	var shop_scene: ShopScene = shop_packed_scene.instantiate() as ShopScene

	_set_scene_offset(shop_scene)
	add_scene_to_scene_tree(shop_scene)
	
	panda.run()
	cart.run()

	_set_game_state(GameState.GO_TO_SHOP)

func _set_game_state(new_state: GameState):
	current_state = new_state
	game_state_changed.emit(new_state)

func _set_combo(combo: int):
	current_combo = combo
	combo_changed.emit(current_combo)

func _set_scene_offset(scene: Node2D):
	scene.position.x = panda.position.x + scene_offset.x

func _save_game():
	GameData.save(game_data)
	SyllabliesData.save(syllablies_data)

func _reset_game_data():
	game_data = GameData.new()
	syllablies_data = SyllabliesData.new()

func _load_game():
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

func add_scene_to_scene_tree(scene: Node2D):
	get_tree().get_root().get_node("Main").add_child(scene)
