extends Resource

class_name SyllabliesData

static var save_version = 1
static var data_path := "user://syllable_data.tres"

@export var current_save_version = 1
@export var syllables: Dictionary = {}
@export var current_progress: int = 0
@export var current_level: Syllable.DIFFICULTY = Syllable.DIFFICULTY.BEGINNER

var voice_id: String

var learning_syllables: Array[Syllable] = []
var current_learning_batch: Array[Syllable] = []

signal progress_changed(percent: int)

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

	_init_syllablies()
	_init_learning_syllables()
	_init_current_learn_batch()

func _add_syllable(id: String, name: String, difficulty: Syllable.DIFFICULTY):
	var syllable = Syllable.new()
	syllable.init(id, name, difficulty)

	if syllables.has(id):
		return

	syllables[id] = syllable


func get_random_syllable() -> Syllable:
	var random_index = randi() % learning_syllables.size()

	return learning_syllables[random_index]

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
	const NEW_SYLLABLES_REPEAT_COUNT = 5
	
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
	_add_syllable("ba", "Ба", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("va", "Ва", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("ga", "Га", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("da", "Да", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("za", "За", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("ka", "Ка", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("la", "Ла", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("ma", "Ма", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("na", "На", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("pa", "Па", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("ra", "Ра", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("sa", "Са", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("ta", "Та", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("fa", "Фа", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("ha", "Ха", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("bo", "Бо", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("vo", "Во", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("go", "Го", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("do", "До", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("zo", "Зо", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("ko", "Ко", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("lo", "Ло", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("mo", "Мо", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("no", "Но", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("po", "По", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("ro", "Ро", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("so", "Со", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("to", "То", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("fo", "Фо", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("ho", "Хо", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("bu", "Бу", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("vu", "Ву", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("gu", "Гу", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("du", "Ду", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("zu", "Зу", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("ku", "Ку", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("lu", "Лу", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("mu", "Му", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("nu", "Ну", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("pu", "Пу", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("ru", "Ру", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("su", "Су", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("tu", "Ту", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("fu", "Фу", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("hu", "Ху", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("bi", "Би", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("vi", "Ви", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("gi", "Ги", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("di", "Ди", Syllable.DIFFICULTY.BEGINNER)
	_add_syllable("zi", "Зи", Syllable.DIFFICULTY.BEGINNER)

	_add_syllable("dom", "Дом", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("kot", "Кот", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("pes", "Пес", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("sun", "Сын", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("mir", "Мир", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("nos", "Нос", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("rot", "Рот", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("luk", "Лук", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("sad", "Сад", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("les", "Лес", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("gus", "Гусь", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("lis", "Лис", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("volk", "Волк", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("med", "Мёд", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("zub", "Зуб", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("sok", "Сок", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("rak", "Рак", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("kub", "Куб", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("bak", "Бак", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("lom", "Лом", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("sir", "Сыр", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("rul", "Руль", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("fen", "Фен", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("pil", "Пил", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("dok", "Док", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("lev", "Лев", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("bus", "Бус", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("fon", "Фон", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("dur", "Дур", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("beg", "Бег", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("put", "Пут", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("gol", "Гол", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("mak", "Мак", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("mel", "Мел", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("pal", "Пал", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("kin", "Кин", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("pol", "Пол", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("van", "Ван", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("tik", "Тик", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("fak", "Фак", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("bil", "Бил", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("gas", "Газ", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("hod", "Ход", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("ton", "Тон", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("gor", "Гор", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("kat", "Кат", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("puh", "Пух", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("rim", "Рим", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("hop", "Хоп", Syllable.DIFFICULTY.INTERMEDIATE)
	_add_syllable("vid", "Вид", Syllable.DIFFICULTY.INTERMEDIATE)

	_add_syllable("mama", "Мама", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("papa", "Папа", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("voda", "Вода", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("ruka", "Рука", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("noga", "Нога", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("goра", "Гора", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("luna", "Луна", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("sova", "Сова", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("rosa", "Роса", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("koza", "Коза", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("lisa", "Лиса", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("muha", "Муха", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("pila", "Пила", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("riba", "Рыба", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("vaza", "Ваза", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("sani", "Сани", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("zubi", "Зубы", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("kivi", "Киви", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("sova", "Сова", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("kora", "Кора", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("dira", "Дыра", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("muha", "Муха", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("kasa", "Каса", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("gusi", "Гуси", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("lapa", "Лапа", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("salo", "Сало", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("nota", "Нота", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("ruka", "Рука", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("sani", "Сани", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("fara", "Фара", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("roza", "Роза", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("telo", "Тело", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("pole", "Поле", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("supa", "Супа", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("kino", "Кино", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("duha", "Духа", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("vata", "Вата", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("lava", "Лава", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("baza", "База", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("kupa", "Купа", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("nora", "Нора", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("moda", "Мода", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("hata", "Хата", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("viza", "Виза", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("sito", "Сито", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("kosa", "Коса", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("lada", "Лада", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("pena", "Пена", Syllable.DIFFICULTY.ADVANCED)
	_add_syllable("sova", "Сова", Syllable.DIFFICULTY.ADVANCED)
