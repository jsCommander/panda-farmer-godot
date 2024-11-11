extends Resource

class_name SyllabliesData

static var save_version = 5
static var data_path := "user://syllable_data.tres"

const syllables_path := "res://assets/syllables"
const logger_name = "SyllableData"

@export var current_save_version = 1
@export var syllables: Dictionary = {}
@export var current_progress: int = 0
@export var current_level: Syllable.DIFFICULTY = Syllable.DIFFICULTY.BEGINNER

var learning_syllables: Array[Syllable] = []
var current_learning_batch: Array[Syllable] = []

static func save(data: SyllabliesData):
	data.current_save_version = save_version
	ResourceSaver.save(data, data_path)

static func load() -> SyllabliesData:
	var old_syllablies_data: SyllabliesData = ResourceLoader.load(data_path)

	if old_syllablies_data == null or old_syllablies_data.current_save_version != save_version:
		return SyllabliesData.new()
	else:
		return old_syllablies_data

func _init():
	_init_syllablies()
	_init_learning_syllables()
	_init_current_learn_batch()

func _add_syllable(id: String, name: String, difficulty: Syllable.DIFFICULTY):
	if syllables.has(id):
		return

	var syllable = Syllable.new()
	syllable.init(id, name, difficulty, syllables_path + "/%s.ogg" % id)

	syllables[id] = syllable


func get_random_syllable() -> Syllable:
	var random_index = randi() % learning_syllables.size()

	return learning_syllables[random_index]

func get_other_syllable(banned_syllable: Syllable) -> Syllable:
	var syllable := get_random_syllable()

	while syllable.id == banned_syllable.id:
		syllable = get_random_syllable()

	return syllable

func update_syllable_stats(id: String, correct: bool):
	var syllable = syllables.get(id)
	syllable.update_stats(correct)
	current_progress = get_avg_progress()

	Logger.debug(logger_name, "update_stats for syllable '%s': learn_rating: %s, moving_learn_rating: %s, total_count: %s, success_count: %s" % [id, syllable.learn_rating, syllable.moving_learn_rating, syllable.total_count, syllable.success_count])

func get_next_syllable() -> Syllable:
	if current_learning_batch.size() == 0:
		_init_current_learn_batch()

	var syllable = current_learning_batch.pop_front()

	return syllable

func get_avg_progress() -> int:
	var total = 0
	
	for syl in syllables.values():
		total += syl.moving_learn_rating
	
	return round(total * 100 / syllables.size())

func _init_current_learn_batch():
	const BATCH_SIZE = 50
	const NEW_SYLLABLES_COUNT = 3
	const NEW_SYLLABLES_REPEAT_COUNT = 3
	
	var batch: Array[Syllable] = []

	var new_syllables = learning_syllables.filter(func(s): return s.current_state == Syllable.STATE.NEW)
	new_syllables.shuffle()

	for i in range(min(NEW_SYLLABLES_COUNT, new_syllables.size())):
		var syllable = new_syllables[i]

		for j in range(NEW_SYLLABLES_REPEAT_COUNT):
			batch.append(syllable)

	var learning_syllables_count = learning_syllables.size() - new_syllables.size()
	var remaining_slots = min(learning_syllables_count, BATCH_SIZE - batch.size())
	var repeated_syllables: Array[Syllable] = []

	for i in range(remaining_slots):
		var syllable = learning_syllables[i]
		repeated_syllables.append(syllable)

	repeated_syllables.shuffle()

	batch.append_array(repeated_syllables)

	current_learning_batch = batch

func _init_learning_syllables():
	var filtered_values: Array[Syllable] = []

	for syllable in syllables.values():
		if syllable.difficulty <= current_level:
			filtered_values.append(syllable)

	filtered_values.sort_custom(func(a, b): return a.urgency > b.urgency)

	learning_syllables = filtered_values

func _init_syllablies():
	const beginner_syllables_list = [
		"ма", "мо", "му", "мы",
		"на", "но", "ну", "ны",
		"ла", "ло", "лу", "лы",
		"ра", "ро", "ру", "ры",
		"мэ", "нэ", "лэ",
	]

	for syllable in beginner_syllables_list:
		_add_syllable(syllable, syllable, Syllable.DIFFICULTY.BEGINNER)
