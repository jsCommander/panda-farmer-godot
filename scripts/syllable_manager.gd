extends Node

# Структура для хранения данных о слоге
class Syllable:
	var id: String
	var name: String
	var shows: int
	var correct_guesses: int

	func _init(p_id: String, p_name: String):
		id = p_id
		name = p_name
		shows = 0
		correct_guesses = 0

# Словарь для хранения всех слогов
var syllables: Dictionary = {}

var voice_id: String

func _ready():
	var voices := DisplayServer.tts_get_voices_for_language("ru")
	self.voice_id = voices[0]
	_init_syllablies()

func _add_syllable(id: String, name: String):
	syllables[id] = Syllable.new(id, name)

func get_syllable(id: String) -> Syllable:
	return syllables.get(id)

func get_random_syllable() -> Syllable:
	var keys = syllables.keys()
	var random_key = keys[randi() % keys.size()]
	return syllables.get(random_key)

func play_syllable(id: String):
	var syllable = syllables.get(id)
	DisplayServer.tts_speak(syllable.name, voice_id)

func _init_syllablies():
	_add_syllable("ba", "Ба")
	_add_syllable("ki", "Ки")
	_add_syllable("mo", "Мо")
	_add_syllable("pa", "Па")
	_add_syllable("ro", "Ро")
	_add_syllable("tu", "Ту")
	_add_syllable("za", "За")
	_add_syllable("la", "Ла")
	_add_syllable("da", "Да")
	_add_syllable("ka", "Ка")
	_add_syllable("va", "Ва")
	_add_syllable("ga", "Га")
	_add_syllable("ne", "Не")
	_add_syllable("se", "Се")
	_add_syllable("an", "Ан")
	_add_syllable("ar", "Ар")
	_add_syllable("er", "Ер")
	_add_syllable("ir", "Ир")
	_add_syllable("or", "Ор")
	_add_syllable("ur", "Ур")
	_add_syllable("as", "Ас")
	_add_syllable("es", "Ес")
	_add_syllable("is", "Ис")
