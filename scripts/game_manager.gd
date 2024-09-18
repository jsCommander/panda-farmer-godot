extends Node

const max_rounds := 20

var panda: Panda
var spawner: Spawner

var correct_sheep: Sheep
var other_sheeps: Array[Sheep] = []

var incorect_audio := AudioStreamPlayer.new()
var correct_audio := AudioStreamPlayer.new()

var game_data: GameData
var game_data_path := "user://game_data.tres"

var syllablies_data: SyllabliesData
var syllablies_data_path := "user://syllable_data.tres"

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

func handle_sheep_hit(sheep: Sheep):
	if sheep != correct_sheep:
		incorect_audio.play()
		sheep.remove()
		set_combo(0)

		await incorect_audio.finished

		syllablies_data.play_syllable(current_syllable.id)
		syllablies_data.update_syllable_stats(current_syllable.id, false)

		_save_game()

		return

	syllablies_data.update_syllable_stats(current_syllable.id, true)
	sheep.remove()

	set_combo(current_combo + 1)

	for i in other_sheeps:
		if i != null:
			i.remove()
		
	other_sheeps = []
	
	game_data.increment_star_count(get_combo_modifier())

	correct_audio.play()
	await correct_audio.finished

	_save_game()
	_setup_new_round()

func _setup_new_round():
	if current_round >= max_rounds:
		_set_game_state(GameState.SHOP)
		return

	current_syllable = syllablies_data.get_next_syllable()

	var syllablies_to_spawn := [
		current_syllable.name,
		syllablies_data.get_other_syllable(current_syllable).name,
		syllablies_data.get_other_syllable(current_syllable).name
	]

	var sheeps = spawner.spawn_array(syllablies_to_spawn)

	correct_sheep = sheeps.pop_front()
	other_sheeps = sheeps

	syllablies_data.play_syllable(current_syllable.id)
	current_round += 1

func _save_game():
	ResourceSaver.save(game_data, game_data_path)
	ResourceSaver.save(syllablies_data, syllablies_data_path)

func _reset_game_data():
	game_data = GameData.new()
	syllablies_data = SyllabliesData.new()

func _load_game():
	var new_game_data: GameData = GameData.new()
	var new_syllablies_data: SyllabliesData = SyllabliesData.new()

	var old_game_data: GameData = ResourceLoader.load(game_data_path)

	if old_game_data == null or old_game_data.save_version != new_game_data.save_version:
		game_data = new_game_data
		ResourceSaver.save(game_data, game_data_path)
	else:
		game_data = old_game_data

	var old_syllablies_data: SyllabliesData = ResourceLoader.load(syllablies_data_path)

	if old_syllablies_data == null or old_syllablies_data.save_version != new_syllablies_data.save_version:
		syllablies_data = new_syllablies_data
		ResourceSaver.save(syllablies_data, syllablies_data_path)
	else:
		syllablies_data = old_syllablies_data


func _set_game_state(new_state: GameState):
	if new_state == GameState.LEVEL:
		current_round = 0
		_setup_new_round()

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
