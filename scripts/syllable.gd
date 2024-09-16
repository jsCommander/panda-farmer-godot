extends Resource

class_name Syllable

@export var id: String
@export var name: String
@export var correct_count: int
@export var total_count: int
@export var percent: int

func _init(_id: String, _name: String):
	id = _id
	name = _name
	correct_count = 0
	total_count = 0
	percent = 0

func update_stats(correct: bool):
	total_count += 1

	if correct:
		correct_count += 1

	if total_count < 2:
		percent = 0
	else:
		percent = round(correct_count * 100 / total_count)
