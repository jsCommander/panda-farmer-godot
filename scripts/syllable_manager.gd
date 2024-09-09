extends Node

# Словарь для хранения всех слогов
var syllables: Dictionary = {}

var voice_id: String

func _ready():
	var voices := DisplayServer.tts_get_voices_for_language("ru")
	self.voice_id = voices[0]
	_init_syllablies()

func add_syllable(id: String, name: String):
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
	add_syllable("ma", "Ма")
	add_syllable("mo", "Мо")
	add_syllable("mu", "Му")
	add_syllable("my", "Мы")
	add_syllable("pa", "Па")
	add_syllable("po", "По")
	add_syllable("pu", "Пу")
	add_syllable("py", "Пы")
	add_syllable("ba", "Ба")
	add_syllable("bo", "Бо")
	add_syllable("bu", "Бу")
	add_syllable("by", "Бы")
	add_syllable("va", "Ва")
	add_syllable("vo", "Во")
	add_syllable("vu", "Ву")
	add_syllable("vy", "Вы")
	add_syllable("fa", "Фа")
	add_syllable("fo", "Фо")
	add_syllable("fu", "Фу")
	add_syllable("fy", "Фы")
	add_syllable("da", "Да")
	add_syllable("do", "До")
	add_syllable("du", "Ду")
	add_syllable("dy", "Ды")
	add_syllable("ta", "Та")
	add_syllable("to", "То")
	add_syllable("tu", "Ту")
	add_syllable("ty", "Ты")
	add_syllable("na", "На")
	add_syllable("no", "Но")
	add_syllable("nu", "Ну")
	add_syllable("ny", "Ны")
	add_syllable("la", "Ла")
	add_syllable("lo", "Ло")
	add_syllable("lu", "Лу")
	add_syllable("ly", "Лы")
	add_syllable("ra", "Ра")
	add_syllable("ro", "Ро")
	add_syllable("ru", "Ру")
	add_syllable("ry", "Ры")
	add_syllable("sa", "Са")
	add_syllable("so", "Со")
	add_syllable("su", "Су")
	add_syllable("sy", "Сы")
	add_syllable("za", "За")
	add_syllable("zo", "Зо")
	add_syllable("zu", "Зу")
	add_syllable("zy", "Зы")
	add_syllable("ka", "Ка")
	add_syllable("ko", "Ко")
	add_syllable("ku", "Ку")
	add_syllable("ky", "Кы")
	add_syllable("ga", "Га")
	add_syllable("go", "Го")
	add_syllable("gu", "Гу")
	add_syllable("gy", "Гы")
	add_syllable("ha", "Ха")
	add_syllable("ho", "Хо")
	add_syllable("hu", "Ху")
	add_syllable("hy", "Хы")
	add_syllable("ya", "Я")
	add_syllable("yo", "Ё")
	add_syllable("yu", "Ю")
	add_syllable("ye", "Е")
