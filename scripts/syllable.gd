extends RefCounted

class_name Syllable

enum STATE {
	NEW,
	LEARNING
}

enum DIFFICULTY {
	BEGINNER,
	INTERMEDIATE,
	ADVANCED
}

var id: String
var name: String
var audio: AudioStream

var success_count: float = 0
var total_count: float = 0
var learn_rating: float = 0

const MOVING_LEARN_RATING_ALPHA: float = 0.1
var moving_learn_rating: float = 0

var last_show_timestamp: float = 0

var urgency: float = 0

var current_state: STATE = STATE.NEW
var difficulty: DIFFICULTY = DIFFICULTY.BEGINNER

var fail_count: float:
	get:
		return total_count - success_count


func init(_id: String, _name: String, _difficulty: DIFFICULTY, audio_path: String):
	id = _id
	name = _name
	difficulty = _difficulty
	audio = load(audio_path)

func update_stats(success: bool):
	total_count += 1
	last_show_timestamp = Time.get_unix_time_from_system()

	if success:
		success_count += 1

	update_learn_rating(success)
	update_urgency()
	update_state()

func update_learn_rating(success: bool):
	learn_rating = success_count / total_count

	var base = moving_learn_rating * (1 - MOVING_LEARN_RATING_ALPHA)
	
	if success:
		moving_learn_rating = base + MOVING_LEARN_RATING_ALPHA
	else:
		moving_learn_rating = base

func update_urgency():
	var time_since_last_show = Time.get_unix_time_from_system() - last_show_timestamp
	var time_factor = time_since_last_show

	var learn_factor = 1 - moving_learn_rating

	urgency = time_factor * learn_factor

func update_state():
	const LEARN_STATE_THRESHOLD = 10

	if current_state == STATE.NEW and total_count > LEARN_STATE_THRESHOLD:
		current_state = STATE.LEARNING
