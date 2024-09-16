extends Resource

class_name SyllabliesData

# Словарь для хранения всех слогов
@export var syllables: Dictionary = {}
@export var current_progress: int = 0

var voice_id: String

signal progress_changed(percent: int)

func _init():
	var voices := DisplayServer.tts_get_voices_for_language("ru")
	self.voice_id = voices[0]
	_init_syllablies()

func add_syllable(id: String, name: String):
	if syllables.has(id):
		return

	var syllable = Syllable.new()
	syllable.init(id, name)

	syllables[id] = syllable

func get_syllable(id: String) -> Syllable:
	return syllables.get(id)

func get_random_syllable() -> Syllable:
	var keys = syllables.keys()
	var random_key = keys[randi() % keys.size()]
	return syllables.get(random_key)

func get_other_syllable(banned_syllable: Syllable) -> Syllable:
	var syllable := get_random_syllable()

	while syllable.id == banned_syllable.id:
		syllable = get_random_syllable()

	return syllable

func play_syllable(id: String):
	var syllable = syllables.get(id)
	DisplayServer.tts_speak(syllable.name, voice_id)

func update_syllable_stats(id: String, correct: bool):
	var syllable = syllables.get(id)
	syllable.update_stats(correct)

	current_progress = get_avg_progress()

	progress_changed.emit(current_progress)

func get_next_syllable() -> Syllable:
	var min_percent = 100
	var min_key: String

	var syllables_array = syllables.values() as Array[Syllable]
	
	for syl in syllables_array:
		if syl.percent < min_percent:
			min_percent = syl.percent
			min_key = syl.id
	
	return syllables.get(min_key)

func get_avg_progress() -> int:
	var total_percent = 0
	
	for syl in syllables.values():
		total_percent += syl.percent
	
	return round(total_percent / syllables.size())

func _init_syllablies():
	add_syllable("dom", "Дом")
	add_syllable("kot", "Кот")
	add_syllable("ris", "Рис")
	add_syllable("les", "Лес")
	add_syllable("nos", "Нос")
	add_syllable("rot", "Рот")
	add_syllable("sto", "Сто")
	add_syllable("dva", "Два")
	add_syllable("tri", "Три")
	add_syllable("mal", "Мал")
	add_syllable("sok", "Сок")
	add_syllable("sad", "Сад")
	add_syllable("rys", "Рысь")
	add_syllable("luk", "Лук")
	add_syllable("car", "Царь")
	add_syllable("osa", "Оса")
	add_syllable("ezhik", "Ёжик")
	add_syllable("lev", "Лев")
	add_syllable("lis", "Лис")
	add_syllable("mak", "Мак")
	add_syllable("med", "Мёд")
	add_syllable("mir", "Мир")
	add_syllable("mysh", "Мышь")
	add_syllable("pol", "Пол")
	add_syllable("ruka", "Рука")
	add_syllable("noga", "Нога")
	add_syllable("son", "Сон")
	add_syllable("syr", "Сыр")
	add_syllable("hor", "Хор")
	add_syllable("chai", "Чай")
	add_syllable("shar", "Шар")
	add_syllable("yod", "Йод")
	add_syllable("kub", "Куб")
	add_syllable("lip", "Лип")
	add_syllable("lom", "Лом")
	add_syllable("luch", "Луч")
	add_syllable("med", "Мед")
	add_syllable("mig", "Миг")
	add_syllable("mol", "Моль")
	add_syllable("mot", "Мот")
	add_syllable("muh", "Мух")
	add_syllable("puh", "Пух")
	add_syllable("pyat", "Пять")
	add_syllable("rak", "Рак")
	add_syllable("ram", "Рам")
	add_syllable("raz", "Раз")
	add_syllable("rok", "Рок")
	add_syllable("roz", "Роз")
	add_syllable("rul", "Руль")
	add_syllable("ryad", "Ряд")
	add_syllable("sam", "Сам")
	add_syllable("sem", "Семь")
	add_syllable("sin", "Син")
	add_syllable("sir", "Сир")
	add_syllable("suk", "Сук")
	add_syllable("sum", "Сум")
	add_syllable("tak", "Так")
	add_syllable("tam", "Там")
	add_syllable("ten", "Тень")
	add_syllable("tih", "Тих")
	add_syllable("tim", "Тим")
	add_syllable("ton", "Тон")
	add_syllable("top", "Топ")
	add_syllable("tor", "Тор")
	add_syllable("tut", "Тут")
	add_syllable("tyk", "Тык")
	add_syllable("uha", "Уха")
	add_syllable("ura", "Ура")
	add_syllable("us", "Ус")
	add_syllable("usy", "Усы")
	add_syllable("uh", "Ух")
	add_syllable("fil", "Филь")
	add_syllable("fon", "Фон")
	add_syllable("hod", "Ход")
	add_syllable("hom", "Хом")
	add_syllable("hram", "Храм")
	add_syllable("hren", "Хрен")
	add_syllable("ceh", "Цех")
	add_syllable("char", "Чар")
	add_syllable("chih", "Чих")
	add_syllable("shal", "Шаль")
	add_syllable("shag", "Шаг")
	add_syllable("shum", "Шум")
	add_syllable("shchit", "Щит")
	add_syllable("era", "Эра")
	add_syllable("eto", "Это")
	add_syllable("yug", "Юг")
	add_syllable("yula", "Юла")
	add_syllable("yah", "Ях")
	add_syllable("yad", "Яд")
	add_syllable("yama", "Яма")
	add_syllable("yan", "Ян")
	add_syllable("yar", "Яр")
	add_syllable("yes", "Яс")
	add_syllable("bol", "Боль")
	add_syllable("byk", "Бык")
	add_syllable("vek", "Век")
	add_syllable("vol", "Вол")
	add_syllable("vor", "Вор")
