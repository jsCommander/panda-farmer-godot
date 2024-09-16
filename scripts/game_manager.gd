extends Node

const max_rounds := 15

var panda: Panda
var spawner: Spawner

var sheep_tail: Array[Sheep] = []
var correct_sheep: Sheep
var other_sheeps: Array[Sheep] = []

var incorect_audio := AudioStreamPlayer.new()
var correct_audio := AudioStreamPlayer.new()

var game_data: GameDataResource
var game_data_path := "user://game_data.tres"

enum GameState {
	LEVEL,
	SHOP,
}

var current_state: GameState = GameState.LEVEL
var current_round: int = 0

var current_combo: int = 0
var current_syllable: Syllable

signal game_state_changed(new_state: GameState)
signal combo_changed(combo: int)

func _ready():
	_load_game()
	
	game_data = GameDataResource.new()

	incorect_audio.stream = load("res://assets/music/explosion.wav")
	add_child(incorect_audio)

	incorect_audio.volume_db = -20

	correct_audio.stream = load("res://assets/music/powerUp.wav")
	add_child(correct_audio)

func set_panda(new_panda: Node2D):
	panda = new_panda

func set_spawner(new_spawner: Spawner):
	spawner = new_spawner
	_setup_new_round()

func append_sheep(sheep: Sheep):
	if sheep != correct_sheep:
		incorect_audio.play()
		sheep.remove()
		set_combo(0)

		await incorect_audio.finished

		SyllableManager.play_syllable(current_syllable.id)

		return

	sheep_tail.push_back(sheep)
	set_combo(current_combo + 1)

	for i in other_sheeps:
		if i != null:
			i.remove()
		
	other_sheeps = []
	evolve_sheeps()
	_rearange_sheeps()
	
	game_data.increment_star_count(get_combo_modifier())

	correct_audio.play()
	await correct_audio.finished

	_setup_new_round()

func _rearange_sheeps():
	if sheep_tail.size() == 0:
		return

	var first_sheep = sheep_tail[0]

	first_sheep.set_follow_target(panda)

	for i in range(1, sheep_tail.size()):
		var current_sheep = sheep_tail[i]
		var previous_sheep = sheep_tail[i - 1]
		current_sheep.set_follow_target(previous_sheep)

func evolve_sheeps():
	var normal_sheep_indexes = []
	var golden_sheep_indexes = []

	for i in range(sheep_tail.size()):
		var current_sheep = sheep_tail[i]

		if current_sheep.sheep_type == Sheep.SheepType.NORMAL:
			normal_sheep_indexes.push_back(i)
		elif current_sheep.sheep_type == Sheep.SheepType.GOLDEN:
			golden_sheep_indexes.push_back(i)


	if normal_sheep_indexes.size() > 2:
		var sheep_to_evolve = sheep_tail[normal_sheep_indexes[0]]
		sheep_to_evolve.update_sheep_type(Sheep.SheepType.GOLDEN)

		for i in range(1, normal_sheep_indexes.size()):
			var current_sheep = sheep_tail[normal_sheep_indexes[i]]
			current_sheep.remove()
			sheep_tail[normal_sheep_indexes[i]] = null


	if golden_sheep_indexes.size() > 2:
		var sheep_to_evolve = sheep_tail[golden_sheep_indexes[0]]
		sheep_to_evolve.update_sheep_type(Sheep.SheepType.DIAMOND)

		for i in range(1, golden_sheep_indexes.size()):
			var current_sheep = sheep_tail[golden_sheep_indexes[i]]
			current_sheep.remove()
			sheep_tail[golden_sheep_indexes[i]] = null

	# Удаляем пустые элементы
	sheep_tail = sheep_tail.filter(func(x): return x != null)


func _setup_new_round():
	if current_round >= max_rounds:
		_set_game_state(GameState.SHOP)
		return

	current_syllable = SyllableManager.get_random_syllable()

	var sheeps = spawner.spawn_array([current_syllable.name, _get_other_syllable(current_syllable).name, _get_other_syllable(current_syllable).name])

	correct_sheep = sheeps.pop_front()
	other_sheeps = sheeps

	SyllableManager.play_syllable(current_syllable.id)
	current_round += 1

func _get_other_syllable(correct_syllable: Syllable) -> Syllable:
	var syllable := SyllableManager.get_random_syllable()

	while syllable.id == correct_syllable.id:
		syllable = SyllableManager.get_random_syllable()

	return syllable

func _save_game():
	ResourceSaver.save(game_data, game_data_path)

func _load_game():
	var data = ResourceLoader.load(game_data_path)

	if data != null:
		game_data = data
	else:
		game_data = GameDataResource.new()
		_save_game()

func _set_game_state(new_state: GameState):
	if new_state == GameState.LEVEL:
		current_round = 0
		_setup_new_round()
		
	if new_state == GameState.SHOP:
		_clear_sheeps()

	current_state = new_state
	game_state_changed.emit(new_state)

func _clear_sheeps():
	for i in sheep_tail:
		i.remove()

	sheep_tail = []

func set_combo(combo: int):
	current_combo = combo
	combo_changed.emit(current_combo)

func get_combo_aura_color() -> Color:
	if current_combo > 15:
		return Color.CRIMSON

	if current_combo > 12:
		return Color.PURPLE

	if current_combo > 9:
		return Color.AQUA

	if current_combo > 6:
		return Color.RED
		
	if current_combo > 3:
		return Color.GOLD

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
