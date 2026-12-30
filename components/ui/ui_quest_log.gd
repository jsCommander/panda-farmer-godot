extends BaseDialog

# --- Enums ---

enum Destination { PORT = -1, NONE = -2 }

# --- Constants ---

const Prisoner = preload("res://components/world/prisoner.gd")
const SHIP: Texture2D = preload("res://assets/images/workshop/skiff.png")

# --- @onready ---

@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var heading: Label = %Heading
@onready var tasks: ItemList = %Tasks
@onready var goal: Label = %Goal
@onready var step: Label = %Step
@onready var travel: Button = %Travel
@onready var back: Button = %Back
@onready var story: Button = %Story

# --- State ---

var _steps: Array[String] = []
var _targets: Array[int] = []

# --- Lifecycle ---

func _ready() -> void:
	tasks.item_selected.connect(_on_selected)
	travel.pressed.connect(_on_travel)
	back.pressed.connect(close_dialog.bind({}))
	story.pressed.connect(close_dialog.bind({"story": true}))

# --- Handlers ---

func _on_selected(index: int) -> void:
	goal.text = tasks.get_item_text(index)
	step.text = _steps[index]
	travel.visible = _targets[index] != Destination.NONE
	travel.text = "К причалу" if _targets[index] == Destination.PORT else "Идти к цели"


func _on_travel() -> void:
	var target: int = _targets[tasks.get_selected_items()[0]]
	close_dialog({"port": true} if target == Destination.PORT else {"encounter": target})

# --- Public ---

func set_data(data: Dictionary) -> void:
	var zone: ZoneData = data.zone
	var campaign: CampaignData = PD.campaign
	heading.text = "Задания · " + zone.display_name
	story.text = "Вспомнить разговор"
	var forest: bool = zone.id == "forest"
	if forest:
		_crew_tasks(campaign)
	if zone.id == "robots" and not campaign.trainer_rescued and campaign.level_state(CampaignData.TRAINER_GUARD) >= Constants.LevelState.COMPLETED:
		_add("Спасти тренера", Prisoner.TRAINER, "Открой клетку в роще. Сова полетит на корабль вместе с Ростком-лекарем.", 1)
	if not campaign.is_zone_completed(zone):
		var defeated: int = campaign.defeated_lieutenants(zone)
		var boss: EnemyData = zone.levels.back().opponent(0)
		var name_label: String = boss.display_name.get_slice(" · ", 0)
		var places: Array[String] = zone.guard_places()
		for i: int in CampaignData.LIEUTENANTS:
			if campaign.level_state(zone.levels[i].id) >= Constants.LevelState.COMPLETED:
				continue
			var enemy: EnemyData = zone.levels[i].opponent(i)
			var instruction: String = "Победи отряд %s. Страж с ключом — %s. Ключ откроет один из трёх замков на севере." % [
				places[i], enemy.display_name.get_slice(" · ", 0)]
			if forest and i in [0, 2] and not campaign.rescued(i == 2):
				instruction += " Затем открой клетку."
			elif zone.levels[i].id == CampaignData.TRAINER_GUARD and not campaign.trainer_rescued:
				instruction += " Открой клетку Совы, чтобы получить первого питомца."
			_add(campaign.key_task(zone, i), preload("res://assets/images/icons/rough/guardian_key.png"), instruction, i)
		if defeated < CampaignData.LIEUTENANTS:
			_add("Ворота: %d из %d" % [defeated, CampaignData.LIEUTENANTS], preload("res://assets/images/icons/rough/lock.png"),
				"За воротами — %s. Выполни задания с ключами в любом порядке." % name_label, Destination.NONE)
		else:
			_add("Победить босса", boss.texture, "Ворота открыты. Иди на север и победи босса «%s»." % name_label, zone.levels.size() - 1)
	elif tasks.item_count == 0:
		_add("Остров в безопасности", zone.guide, "Босс побеждён. Выбери следующий остров на карте на палубе.", Destination.PORT)
	_add_learning()
	tasks.select(0)
	_on_selected(0)

# --- Private ---

func _add_learning() -> void:
	var course: QuestionPicker = QuestionPicker.new(PD.campaign.learning_course.vocabulary(), PD.player.learning_snapshot())
	var book: Texture2D = preload("res://assets/images/icons/rough/book.png")
	if course.completed_blocks == course.block_count():
		_add("Повторение", book, "Все блоки пройдены. В бою и в кузнице повторяй слова из всего курса.", Destination.NONE)
		return
	var block: Array[QuestionPicker.Word] = course.current_words()
	var learned: int = 0
	for word: QuestionPicker.Word in block:
		learned += int(word.learned())
	_add("Слова: %d из %d" % [learned, block.size()], book,
		"Блок %d из %d. Закрепи каждое слово: от %d ответов с точностью от %d%%. На всех островах и в кузнице идёт один курс. Иногда возвращаются знакомые слова." % [
			course.completed_blocks + 1, course.block_count(), Constants.LEARNING_CONFIDENT_MIN_ANSWERS, Constants.LEARNING_CONFIDENT_ACCURACY], Destination.NONE)


func _crew_tasks(campaign: CampaignData) -> void:
	if not campaign.merchant_rescued and campaign.guard_defeated(false):
		_add("Спасти торговца", Prisoner.MERCHANT, "Открой клетку в западной чаще. Торговец отнесёт доски капитану.", 0)
	elif campaign.merchant_rescued and campaign.ship_level == 0:
		_add("Починить корабль", SHIP, "Поговори с капитаном и перетащи доски на пробоину. Ремонт восстановит лавку и кузницу.", Destination.PORT)
	if not campaign.smith_rescued and campaign.guard_defeated(true):
		_add("Спасти кузнеца", Prisoner.SMITH, "Открой клетку на восточном утёсе. Кузнец пойдёт на корабль.", 2)


func _add(title: String, icon: Texture2D, instruction: String, target: int) -> void:
	tasks.add_item(title, icon)
	_steps.append(instruction)
	_targets.append(target)
