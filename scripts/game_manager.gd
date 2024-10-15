extends Node

const animals_selection_packed_scene: PackedScene = preload("res://scenes/animals_selection/animals_selection.tscn")
const animals_unload_packed_scene: PackedScene = preload("res://scenes/animals_unload/animals_unload.tscn")
const scene_offset := Vector2(2500, 130)

enum GameState {
	RUNNING_TO_NEXT_SCENE,
	WAITING_ANIMALS_SELECTION
}

enum GameScene {
	ANIMALS_SELECTION,
	ANIMALS_UNLOAD,
	SHOP
}

var current_state: GameState = GameState.RUNNING_TO_NEXT_SCENE
var current_scene: GameScene = GameScene.ANIMALS_SELECTION
var animals_selection_round_count: int = 0

var panda: Panda
var cart: Cart
var current_syllable: Syllable

var cart_animals: Array[Globals.AnimalType] = []

var incorect_audio := AudioStreamPlayer.new()
var correct_audio := AudioStreamPlayer.new()

var game_data: GameData
var syllablies_data: SyllabliesData

var current_combo: int = 0

signal game_state_changed(new_state: GameState)
signal game_scene_changed(new_scene: GameScene)
signal combo_changed(combo: int)
signal cart_animals_changed(animals: Array[Globals.AnimalType])

func _ready():
	_load_game()
	
	incorect_audio.stream = load("res://assets/music/explosion.wav")
	add_child(incorect_audio)

	incorect_audio.volume_db = -20

	correct_audio.stream = load("res://assets/music/powerUp.wav")
	add_child(correct_audio)

func set_panda(_panda: Panda):
	panda = _panda

func set_cart(_cart: Cart):
	cart = _cart

func can_select_animals() -> bool:
	return current_state == GameState.WAITING_ANIMALS_SELECTION

func handle_animal_selected(_sheep: Sheep):
	var is_correct: bool = _sheep.syllable.id == current_syllable.id
	var audio_to_play := correct_audio if is_correct else incorect_audio

	if !is_correct:
		_set_combo(0)
	else:
		_set_combo(current_combo + 1)
		game_data.increment_star_count(get_combo_modifier())
		_sheep.wait_for_pickup()

	audio_to_play.play()
	syllablies_data.update_syllable_stats(current_syllable.id, is_correct)

	_save_game()
	_setup_next_scene()

func handle_animal_hit_cart_jump_area(animal: Sheep):
	if animal.is_waiting_to_pickup():
		animal.land_to_cart()

func handle_panda_arrived_to_current_scene():
	panda.wait()
	cart.wait()

	if current_scene == GameScene.ANIMALS_SELECTION:
		syllablies_data.play_syllable(current_syllable.id)
		current_state = GameState.WAITING_ANIMALS_SELECTION

func handle_animal_hit_cart(animal: Sheep):
	if !animal.is_landing_to_cart():
		return

	_add_animal_to_cart(Globals.AnimalType.SHEEP)
	animal.queue_free()

func _setup_next_scene():
	_set_game_state(GameState.RUNNING_TO_NEXT_SCENE)

	if animals_selection_round_count > Globals.cart_capacity:
		_setup_animals_unload_scene()
		return

	if current_scene == GameScene.ANIMALS_UNLOAD:
		_setup_shop_scene()
		return

	_setup_animals_selection_scene()

func _setup_animals_selection_scene():
	var animals_selection_scene: AnimalsSelectionScene = animals_selection_packed_scene.instantiate() as AnimalsSelectionScene

	_set_scene_offset(animals_selection_scene)
	add_child(animals_selection_scene)
	var syllablies: Array[Syllable] = []

	current_syllable = syllablies_data.get_next_syllable()
	syllablies.append(current_syllable)
	syllablies.append(syllablies_data.get_other_syllable(current_syllable))
	syllablies.append(syllablies_data.get_other_syllable(current_syllable))

	animals_selection_scene.spawn_animals(syllablies)
	
	panda.run()
	cart.run()

	_set_current_scene(GameScene.ANIMALS_SELECTION)
	animals_selection_round_count += 1

func _setup_animals_unload_scene():
	var animals_unload_scene: AnimalsUnloadScene = animals_unload_packed_scene.instantiate() as AnimalsUnloadScene

	_set_scene_offset(animals_unload_scene)
	add_child(animals_unload_scene)
	
	panda.run()
	cart.run()

	_set_current_scene(GameScene.ANIMALS_UNLOAD)

func _setup_shop_scene():
	pass

func _set_current_scene(new_scene: GameScene):
	current_scene = new_scene
	game_scene_changed.emit(new_scene)

func _set_game_state(new_state: GameState):
	current_state = new_state
	game_state_changed.emit(new_state)

func _set_combo(combo: int):
	current_combo = combo
	combo_changed.emit(current_combo)

func _set_scene_offset(scene: Node2D):
	scene.position = panda.position + scene_offset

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

func _add_animal_to_cart(animal_type: Globals.AnimalType):
	cart_animals.append(animal_type)
	cart_animals_changed.emit(cart_animals)
