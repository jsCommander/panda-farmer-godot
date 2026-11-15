class_name QuestionSampler extends RefCounted

# --- State ---

var _deck: LearningDeck
var _rng: RandomNumberGenerator
var _remaining: Array[LearningEntry] = []
var _previous: LearningEntry
var _entries: Array[LearningEntry] = []

# --- Lifecycle ---

func _init(deck: LearningDeck, rng: RandomNumberGenerator) -> void:
	_deck = deck
	_rng = rng
	_entries = deck.question_entries()

# --- Public ---

func next_entry() -> LearningEntry:
	if _remaining.is_empty():
		_remaining.assign(LearningUtils.shuffled_copy(_entries, _rng))
		if _remaining.size() > 1 and _remaining.back() == _previous:
			var first: LearningEntry = _remaining[0]
			_remaining[0] = _remaining.back()
			_remaining[_remaining.size() - 1] = first
	_previous = _remaining.pop_back()
	return _previous


func options_for(entry: LearningEntry, health: Array[int]) -> Array[LearningEntry]:
	var alive: Array[int] = []
	for slot: int in health.size():
		if health[slot] > 0:
			alive.append(slot)
	var options: Array[LearningEntry] = []
	options.resize(health.size())
	if alive.is_empty():
		return options
	var correct_slot: int = alive[_rng.randi_range(0, alive.size() - 1)]
	options[correct_slot] = entry
	var distractors: Array[LearningEntry] = []
	for candidate: LearningEntry in _entries:
		if candidate.answer != entry.answer:
			distractors.append(candidate)
	distractors.assign(LearningUtils.shuffled_copy(distractors, _rng))
	for slot: int in alive:
		if slot != correct_slot:
			options[slot] = distractors.pop_back()
	return options


func answer_options(entry: LearningEntry) -> Array[LearningEntry]:
	# Answers are independent of enemy count, health and formation.
	return options_for(entry, [1, 1, 1])
