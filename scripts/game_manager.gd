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
	spawner.spawn(0)

func append_sheep(sheep: Sheep):
	sheep_tail.insert(sheep.sheep_number, sheep)


	_remove_match_3_sheep()
	_rearange_sheeps()

	spawn_sheep()


func spawn_sheep():
	var random_tail_slot = 0;

	if sheep_tail.size() > 0:
		random_tail_slot = randi() % sheep_tail.size()

	spawner.spawn(random_tail_slot)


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
	first_sheep.set_number(0)

	for i in range(1, sheep_tail.size()):
		var current_sheep = sheep_tail[i]
		var previous_sheep = sheep_tail[i - 1]
		current_sheep.set_follow_target(previous_sheep)
		current_sheep.set_number(i)

func _remove_match_3_sheep():
	var max_index = sheep_tail.size()

	if max_index < 3:
		return

	for i in range(0, max_index - 2):
		var current_sheep := sheep_tail[i]
		var next_sheep := sheep_tail[i + 1]
		var next_next_sheep := sheep_tail[i + 2]

		if current_sheep.sheep_color == next_sheep.sheep_color and next_sheep.sheep_color == next_next_sheep.sheep_color:
			_increment_score()
			current_sheep.remove()
			next_sheep.remove()
			next_next_sheep.remove()

			sheep_tail = sheep_tail.slice(0, i) + sheep_tail.slice(i + 3)

			_remove_match_3_sheep()
			break

func _get_first_sheep() -> Sheep:
	if sheep_tail.size() == 0:
		return null

	return sheep_tail[0]

func _increment_score():
	score += 1
	score_updated.emit(score)
