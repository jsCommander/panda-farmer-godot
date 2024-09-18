extends Resource

class_name SyllabliesData

enum Level {
	BEGINER,
	INTERMEDIATE,
	ADVANCED
}

static var save_version = 1
static var data_path := "user://syllable_data.tres"

@export var current_save_version = 1
@export var begginer_syllables: Dictionary = {}
@export var intermediate_syllables: Dictionary = {}
@export var advanced_syllables: Dictionary = {}
@export var current_progress: int = 0
@export var current_level: Level = Level.BEGINER

var voice_id: String

signal progress_changed(percent: int)
signal level_changed(level: Level)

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
	var voices := DisplayServer.tts_get_voices_for_language("ru")
	self.voice_id = voices[0]
	_init_beginner_syllablies()
	_init_intermediate_syllablies()
	_init_advanced_syllablies()

func add_syllable(id: String, name: String, level: Level):
	var syllable = Syllable.new()
	syllable.init(id, name)

	var syllables = get_syllable_dictionary(level)

	if syllables.has(id):
		return

	syllables[id] = syllable


func get_random_syllable() -> Syllable:
	var syllables = get_syllable_dictionary(current_level)

	var keys = syllables.keys()
	var random_key = keys[randi() % keys.size()]

	return syllables.get(random_key)

func get_other_syllable(banned_syllable: Syllable) -> Syllable:
	var syllable := get_random_syllable()

	while syllable.id == banned_syllable.id:
		syllable = get_random_syllable()

	return syllable

func play_syllable(id: String):
	var syllable = get_syllable_dictionary(current_level).get(id)
	DisplayServer.tts_speak(syllable.name, voice_id)

func update_syllable_stats(id: String, correct: bool):
	var syllable = get_syllable_dictionary(current_level).get(id)
	syllable.update_stats(correct)

	current_progress = get_avg_progress()

	if current_progress >= 80:
		match current_level:
			Level.BEGINER:
				current_level = Level.INTERMEDIATE
			Level.INTERMEDIATE:
				current_level = Level.ADVANCED

		current_progress = get_avg_progress()

	progress_changed.emit(current_progress)

func get_next_syllable() -> Syllable:
	var min_percent = 100
	var min_key: String

	var syllables = get_syllable_dictionary(current_level)

	var syllables_array = syllables.values() as Array[Syllable]
	
	for syl in syllables_array:
		if syl.percent < min_percent:
			min_percent = syl.percent
			min_key = syl.id
	
	return syllables.get(min_key)

func get_avg_progress() -> int:
	var total_percent = 0

	var syllables = get_syllable_dictionary(current_level)
	
	for syl in syllables.values():
		total_percent += syl.percent
	
	return round(total_percent / syllables.size())

func get_syllable_dictionary(level: Level) -> Dictionary:
	match level:
		Level.BEGINER:
			return begginer_syllables
		Level.INTERMEDIATE:
			return intermediate_syllables
		Level.ADVANCED:
			return advanced_syllables
			
	assert(true, "can't get dict")

	return {}

func _init_beginner_syllablies():
	add_syllable("ba", "Ба", Level.BEGINER)
	add_syllable("va", "Ва", Level.BEGINER)
	add_syllable("ga", "Га", Level.BEGINER)
	add_syllable("da", "Да", Level.BEGINER)
	add_syllable("za", "За", Level.BEGINER)
	add_syllable("ka", "Ка", Level.BEGINER)
	add_syllable("la", "Ла", Level.BEGINER)
	add_syllable("ma", "Ма", Level.BEGINER)
	add_syllable("na", "На", Level.BEGINER)
	add_syllable("pa", "Па", Level.BEGINER)
	add_syllable("ra", "Ра", Level.BEGINER)
	add_syllable("sa", "Са", Level.BEGINER)
	add_syllable("ta", "Та", Level.BEGINER)
	add_syllable("fa", "Фа", Level.BEGINER)
	add_syllable("ha", "Ха", Level.BEGINER)
	add_syllable("bo", "Бо", Level.BEGINER)
	add_syllable("vo", "Во", Level.BEGINER)
	add_syllable("go", "Го", Level.BEGINER)
	add_syllable("do", "До", Level.BEGINER)
	add_syllable("zo", "Зо", Level.BEGINER)
	add_syllable("ko", "Ко", Level.BEGINER)
	add_syllable("lo", "Ло", Level.BEGINER)
	add_syllable("mo", "Мо", Level.BEGINER)
	add_syllable("no", "Но", Level.BEGINER)
	add_syllable("po", "По", Level.BEGINER)
	add_syllable("ro", "Ро", Level.BEGINER)
	add_syllable("so", "Со", Level.BEGINER)
	add_syllable("to", "То", Level.BEGINER)
	add_syllable("fo", "Фо", Level.BEGINER)
	add_syllable("ho", "Хо", Level.BEGINER)
	add_syllable("bu", "Бу", Level.BEGINER)
	add_syllable("vu", "Ву", Level.BEGINER)
	add_syllable("gu", "Гу", Level.BEGINER)
	add_syllable("du", "Ду", Level.BEGINER)
	add_syllable("zu", "Зу", Level.BEGINER)
	add_syllable("ku", "Ку", Level.BEGINER)
	add_syllable("lu", "Лу", Level.BEGINER)
	add_syllable("mu", "Му", Level.BEGINER)
	add_syllable("nu", "Ну", Level.BEGINER)
	add_syllable("pu", "Пу", Level.BEGINER)
	add_syllable("ru", "Ру", Level.BEGINER)
	add_syllable("su", "Су", Level.BEGINER)
	add_syllable("tu", "Ту", Level.BEGINER)
	add_syllable("fu", "Фу", Level.BEGINER)
	add_syllable("hu", "Ху", Level.BEGINER)
	add_syllable("bi", "Би", Level.BEGINER)
	add_syllable("vi", "Ви", Level.BEGINER)
	add_syllable("gi", "Ги", Level.BEGINER)
	add_syllable("di", "Ди", Level.BEGINER)
	add_syllable("zi", "Зи", Level.BEGINER)


func _init_intermediate_syllablies():
	add_syllable("dom", "Дом", Level.INTERMEDIATE)
	add_syllable("kot", "Кот", Level.INTERMEDIATE)
	add_syllable("pes", "Пес", Level.INTERMEDIATE)
	add_syllable("sun", "Сын", Level.INTERMEDIATE)
	add_syllable("mir", "Мир", Level.INTERMEDIATE)
	add_syllable("nos", "Нос", Level.INTERMEDIATE)
	add_syllable("rot", "Рот", Level.INTERMEDIATE)
	add_syllable("luk", "Лук", Level.INTERMEDIATE)
	add_syllable("sad", "Сад", Level.INTERMEDIATE)
	add_syllable("les", "Лес", Level.INTERMEDIATE)
	add_syllable("gus", "Гусь", Level.INTERMEDIATE)
	add_syllable("lis", "Лис", Level.INTERMEDIATE)
	add_syllable("volk", "Волк", Level.INTERMEDIATE)
	add_syllable("med", "Мёд", Level.INTERMEDIATE)
	add_syllable("zub", "Зуб", Level.INTERMEDIATE)
	add_syllable("sok", "Сок", Level.INTERMEDIATE)
	add_syllable("rak", "Рак", Level.INTERMEDIATE)
	add_syllable("kub", "Куб", Level.INTERMEDIATE)
	add_syllable("bak", "Бак", Level.INTERMEDIATE)
	add_syllable("lom", "Лом", Level.INTERMEDIATE)
	add_syllable("sir", "Сыр", Level.INTERMEDIATE)
	add_syllable("rul", "Руль", Level.INTERMEDIATE)
	add_syllable("fen", "Фен", Level.INTERMEDIATE)
	add_syllable("pil", "Пил", Level.INTERMEDIATE)
	add_syllable("dok", "Док", Level.INTERMEDIATE)
	add_syllable("lev", "Лев", Level.INTERMEDIATE)
	add_syllable("bus", "Бус", Level.INTERMEDIATE)
	add_syllable("fon", "Фон", Level.INTERMEDIATE)
	add_syllable("dur", "Дур", Level.INTERMEDIATE)
	add_syllable("beg", "Бег", Level.INTERMEDIATE)
	add_syllable("put", "Пут", Level.INTERMEDIATE)
	add_syllable("gol", "Гол", Level.INTERMEDIATE)
	add_syllable("mak", "Мак", Level.INTERMEDIATE)
	add_syllable("mel", "Мел", Level.INTERMEDIATE)
	add_syllable("pal", "Пал", Level.INTERMEDIATE)
	add_syllable("kin", "Кин", Level.INTERMEDIATE)
	add_syllable("pol", "Пол", Level.INTERMEDIATE)
	add_syllable("van", "Ван", Level.INTERMEDIATE)
	add_syllable("tik", "Тик", Level.INTERMEDIATE)
	add_syllable("fak", "Фак", Level.INTERMEDIATE)
	add_syllable("bil", "Бил", Level.INTERMEDIATE)
	add_syllable("gas", "Газ", Level.INTERMEDIATE)
	add_syllable("hod", "Ход", Level.INTERMEDIATE)
	add_syllable("ton", "Тон", Level.INTERMEDIATE)
	add_syllable("gor", "Гор", Level.INTERMEDIATE)
	add_syllable("kat", "Кат", Level.INTERMEDIATE)
	add_syllable("puh", "Пух", Level.INTERMEDIATE)
	add_syllable("rim", "Рим", Level.INTERMEDIATE)
	add_syllable("hop", "Хоп", Level.INTERMEDIATE)
	add_syllable("vid", "Вид", Level.INTERMEDIATE)

func _init_advanced_syllablies():
	add_syllable("mama", "Мама", Level.ADVANCED)
	add_syllable("papa", "Папа", Level.ADVANCED)
	add_syllable("voda", "Вода", Level.ADVANCED)
	add_syllable("ruka", "Рука", Level.ADVANCED)
	add_syllable("noga", "Нога", Level.ADVANCED)
	add_syllable("goра", "Гора", Level.ADVANCED)
	add_syllable("luna", "Луна", Level.ADVANCED)
	add_syllable("sova", "Сова", Level.ADVANCED)
	add_syllable("rosa", "Роса", Level.ADVANCED)
	add_syllable("koza", "Коза", Level.ADVANCED)
	add_syllable("lisa", "Лиса", Level.ADVANCED)
	add_syllable("muha", "Муха", Level.ADVANCED)
	add_syllable("pila", "Пила", Level.ADVANCED)
	add_syllable("riba", "Рыба", Level.ADVANCED)
	add_syllable("vaza", "Ваза", Level.ADVANCED)
	add_syllable("sani", "Сани", Level.ADVANCED)
	add_syllable("zubi", "Зубы", Level.ADVANCED)
	add_syllable("kivi", "Киви", Level.ADVANCED)
	add_syllable("sova", "Сова", Level.ADVANCED)
	add_syllable("kora", "Кора", Level.ADVANCED)
	add_syllable("dira", "Дыра", Level.ADVANCED)
	add_syllable("muha", "Муха", Level.ADVANCED)
	add_syllable("kasa", "Каса", Level.ADVANCED)
	add_syllable("gusi", "Гуси", Level.ADVANCED)
	add_syllable("lapa", "Лапа", Level.ADVANCED)
	add_syllable("salo", "Сало", Level.ADVANCED)
	add_syllable("nota", "Нота", Level.ADVANCED)
	add_syllable("ruka", "Рука", Level.ADVANCED)
	add_syllable("sani", "Сани", Level.ADVANCED)
	add_syllable("fara", "Фара", Level.ADVANCED)
	add_syllable("roza", "Роза", Level.ADVANCED)
	add_syllable("telo", "Тело", Level.ADVANCED)
	add_syllable("pole", "Поле", Level.ADVANCED)
	add_syllable("supa", "Супа", Level.ADVANCED)
	add_syllable("kino", "Кино", Level.ADVANCED)
	add_syllable("duha", "Духа", Level.ADVANCED)
	add_syllable("vata", "Вата", Level.ADVANCED)
	add_syllable("lava", "Лава", Level.ADVANCED)
	add_syllable("baza", "База", Level.ADVANCED)
	add_syllable("kupa", "Купа", Level.ADVANCED)
	add_syllable("nora", "Нора", Level.ADVANCED)
	add_syllable("moda", "Мода", Level.ADVANCED)
	add_syllable("hata", "Хата", Level.ADVANCED)
	add_syllable("viza", "Виза", Level.ADVANCED)
	add_syllable("sito", "Сито", Level.ADVANCED)
	add_syllable("kosa", "Коса", Level.ADVANCED)
	add_syllable("lada", "Лада", Level.ADVANCED)
	add_syllable("pena", "Пена", Level.ADVANCED)
	add_syllable("sova", "Сова", Level.ADVANCED)
