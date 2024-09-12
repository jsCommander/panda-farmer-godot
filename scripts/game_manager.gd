extends Node

var panda: Panda
var spawner: Spawner

var sheep_tail: Array[Sheep] = []
var correct_sheep: Sheep
var other_sheeps: Array[Sheep] = []

var incorect_audio := AudioStreamPlayer.new()
var correct_audio := AudioStreamPlayer.new()
var score_audio := AudioStreamPlayer.new()

var game_data: GameDataResource
var game_data_path := "user://game_data.tres"

func _ready():
	_load_game()
	
	# game_data = GameDataResource.new()

	incorect_audio.stream = load("res://assets/music/explosion.wav")
	add_child(incorect_audio)
	correct_audio.stream = load("res://assets/music/powerUp.wav")
	add_child(correct_audio)
	score_audio.stream = load("res://assets/music/pickupCoin.wav")
	add_child(score_audio)

func set_panda(new_panda: Node2D):
	panda = new_panda

func set_spawner(new_spawner: Spawner):
	spawner = new_spawner
	_setup_new_round()

func append_sheep(sheep: Sheep):
	if sheep != correct_sheep:
		incorect_audio.play()
		sheep.remove()
		return

	sheep_tail.push_back(sheep)

	for i in other_sheeps:
		if i != null:
			i.remove()
		
	other_sheeps = []
	_rearange_sheeps()
	_update_score()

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

func _update_score():
	#if sheep_tail.size() < 5:
		#return
#
	#for i in sheep_tail:
		#i.remove()
#
	#sheep_tail = []

	score_audio.play()
	
	game_data.increment_star_count(1)
	_save_game()


func _setup_new_round():
	var syllable = SyllableManager.get_random_syllable()

	var sheeps = spawner.spawn_array([syllable.name, _get_other_syllable(syllable).name, _get_other_syllable(syllable).name])

	correct_sheep = sheeps.pop_front()
	other_sheeps = sheeps

	SyllableManager.play_syllable(syllable.id)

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
