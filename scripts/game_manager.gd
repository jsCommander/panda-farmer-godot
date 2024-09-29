extends Node

var spawner_scene: PackedScene = preload("res://scenes/spawner/spawner.tscn")
const spawner_offset := Vector2(2500, 0)

var panda: Panda
var cart: Cart
var sheeps: Array[Sheep] = []
var current_syllable: Syllable

var cart_animals: Array[CartAnimal.AnimalType] = []

var incorect_audio := AudioStreamPlayer.new()
var correct_audio := AudioStreamPlayer.new()

var game_data: GameData
var syllablies_data: SyllabliesData

enum GameState {
	GO_TO_NEXT_SHEEP_PACK,
	WAITING_SHEEP_CHOICE,
	SHOP
}

var current_state: GameState = GameState.GO_TO_NEXT_SHEEP_PACK

var current_combo: int = 0

signal game_state_changed(new_state: GameState)
signal combo_changed(combo: int)
signal cart_animals_changed(animals: Array[CartAnimal.AnimalType])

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

func handle_sheep_selected(_sheep: Sheep):
	var is_correct: bool = _sheep.syllable.id == current_syllable.id
	var audio_to_play := correct_audio if is_correct else incorect_audio

	_disable_sheep_selection()

	if !is_correct:
		set_combo(0)
	else:
		set_combo(current_combo + 1)
		game_data.increment_star_count(get_combo_modifier())
		_sheep.land_to_cart(cart.get_land_area())

	audio_to_play.play()
	syllablies_data.update_syllable_stats(current_syllable.id, is_correct)

	_save_game()
	_setup_new_round()

func handle_panda_arrived_to_sheep_pack():
	panda.wait()
	cart.wait()
	syllablies_data.play_syllable(current_syllable.id)
	_enable_sheep_selection()

func handle_animal_hit_cart(animal: Sheep):
	if !animal.is_landing_to_cart():
		return

	_add_animal_to_cart(CartAnimal.AnimalType.SHEEP)
	animal.queue_free()

func _setup_new_round():
	var new_spawner: Spawner = spawner_scene.instantiate()
	new_spawner.position = panda.position + spawner_offset
	add_child(new_spawner)

	var syllablies: Array[Syllable] = []

	current_syllable = syllablies_data.get_next_syllable()
	syllablies.append(current_syllable)
	syllablies.append(syllablies_data.get_other_syllable(current_syllable))
	syllablies.append(syllablies_data.get_other_syllable(current_syllable))

	sheeps = new_spawner.spawn_sheeps(syllablies)
	
	panda.run()
	cart.run()
func _save_game():
	GameData.save(game_data)
	SyllabliesData.save(syllablies_data)

func _reset_game_data():
	game_data = GameData.new()
	syllablies_data = SyllabliesData.new()

func _load_game():
	game_data = GameData.load()
	syllablies_data = SyllabliesData.load()

func _set_game_state(new_state: GameState):
	current_state = new_state
	game_state_changed.emit(new_state)

func set_combo(combo: int):
	current_combo = combo
	combo_changed.emit(current_combo)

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

func _add_animal_to_cart(animal_type: CartAnimal.AnimalType):
	cart_animals.append(animal_type)
	cart_animals_changed.emit(cart_animals)

func _enable_sheep_selection():
	for sheep in sheeps:
		sheep.set_ready_to_be_selected(true)

func _disable_sheep_selection():
	for sheep in sheeps:
		sheep.set_ready_to_be_selected(false)
