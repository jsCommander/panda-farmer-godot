extends Node

var sheep_tail := []
var panda: Node2D

func set_panda(new_panda: Node2D):
	panda = new_panda

func append_sheep(sheep: Node2D):
	sheep.set_follow_target(panda)
	sheep_tail.push_front(sheep)

	if sheep_tail.size() > 1:
		for i in range(1, sheep_tail.size()):
			var current_sheep = sheep_tail[i]
			var previous_sheep = sheep_tail[i - 1]
			current_sheep.set_follow_target(previous_sheep)
	else:
		sheep.set_follow_target(panda)

func is_position_valid(pos: Vector2) -> bool:
	# Проверка расстояния до панды
	if pos.distance_to(panda.position) < 120:
		return false
	
	# Проверка расстояния до других овец
	for sheep in sheep_tail:
		if pos.distance_to(sheep.position) < 120:
			return false
	
	return true
	
func handle_collision_with_tail(collided_sheep: Node2D):
	return
	if collided_sheep in sheep_tail:
		var collision_index = sheep_tail.find(collided_sheep)
	
		for i in range(collision_index, sheep_tail.size()):
			var sheep_to_remove = sheep_tail[i]
			sheep_to_remove.remove()
			
		sheep_tail = sheep_tail.slice(0, collision_index)
