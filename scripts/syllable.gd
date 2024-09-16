extends RefCounted

class_name Syllable

var id: String
var name: String
var correct_count: int
var total_count: int
var percent: int

func init(_id: String, _name: String):
	id = _id
	name = _name
	correct_count = 0
	total_count = 0
	percent = 0

func update_stats(correct: bool):
	total_count += 1

	if correct:
		correct_count += 1

	if total_count < 4:
		percent = 0
	else:
		percent = round(correct_count * 100 / total_count)
