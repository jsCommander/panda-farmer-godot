extends Node

var panda: Panda
var spawner: Spawner

var inside_barn_point: Node2D
var outside_barn_point: Node2D

var sheep_tail: Array[Sheep] = []

var score := 0

signal score_updated(score: int)

func set_panda(new_panda: Node2D):
	panda = new_panda

func set_inside_barn_point(point: Node2D):
	inside_barn_point = point

func set_outside_barn_point(point: Node2D):
	outside_barn_point = point

func set_spawner(new_spawner: Spawner):
	spawner = new_spawner
	var syllable = SyllableManager.get_random_syllable()
	spawner.spawn(syllable.name)
	SyllableManager.play_syllable(syllable.id)

func append_sheep(sheep: Sheep):
	sheep_tail.push_back(sheep)

	_rearange_sheeps()
	var syllable = SyllableManager.get_random_syllable()
	spawner.spawn(syllable.name)
	SyllableManager.play_syllable(syllable.id)

func has_sheeps() -> bool:
	return sheep_tail.size() > 0

func handle_panda_inside_barn():
	assert(has_sheeps(), "Panda is inside the barn, but there are no sheeps")
	panda.hide_panda()

	var first_sheep = _get_first_sheep()
	first_sheep.set_follow_target(inside_barn_point)


func handle_sheep_inside_barn(sheep: Sheep):
	var sheep_index = sheep_tail.find(sheep)
	sheep.remove()
	sheep_tail = sheep_tail.slice(sheep_index + 1)
	_increment_score()
	
	if has_sheeps():
		var first_sheep = _get_first_sheep()
		first_sheep.set_follow_target(inside_barn_point)
	else:
		panda.position = outside_barn_point.global_position
		panda.show_panda()

func handle_collision_with_tail(collided_sheep: Node2D):
	return
	if collided_sheep in sheep_tail:
		var collision_index = sheep_tail.find(collided_sheep)
	
		for i in range(collision_index, sheep_tail.size()):
			var sheep_to_remove = sheep_tail[i]
			sheep_to_remove.remove()
			
		sheep_tail = sheep_tail.slice(0, collision_index)

func _rearange_sheeps():
	if sheep_tail.size() == 0:
		return

	var first_sheep = sheep_tail[0]

	first_sheep.set_follow_target(panda)

	for i in range(1, sheep_tail.size()):
		var current_sheep = sheep_tail[i]
		var previous_sheep = sheep_tail[i - 1]
		current_sheep.set_follow_target(previous_sheep)

func _get_first_sheep() -> Sheep:
	if sheep_tail.size() == 0:
		return null

	return sheep_tail[0]

func _increment_score():
	score += 1
	score_updated.emit(score)
