class_name MagicForge extends BaseDialog

# --- Constants ---

const QuestionHeader = preload("res://components/ui/ui_question_header.gd")
const QUIZ_SHIFT: float = 320.0

# --- @onready ---

@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var AM: GameAudioManager = Services.require(Constants.SERVICE_AUDIO) as GameAudioManager
@onready var hearth: TextureButton = %Hearth
@onready var greeting: Label = %Greeting
@onready var speech: TextureRect = %Speech
@onready var bench: TextureRect = %Bench
@onready var title: Label = %Title
@onready var message: Label = %Message
@onready var art: TextureRect = %Art
@onready var ring: TextureRect = %Ring
@onready var selection: Control = %Selection
@onready var patterns: Array[ForgePattern] = [%Pattern0, %Pattern1, %Pattern2, %Pattern3]
@onready var edges: Array[TextureRect] = [%Edge0, %Edge1, %Edge2, %Edge3]
@onready var captions: Array[Label] = [%Caption0, %Caption1, %Caption2, %Caption3]
@onready var previous: Button = %Prev
@onready var next: Button = %Next
@onready var materials: Control = %Materials
@onready var sources: Array[Ingredient] = [%Ore, %Essence]
@onready var sockets: Array[Ingredient] = [%OreSlot, %EssenceSlot]
@onready var stock: Array[Label] = [%OreCount, %EssenceCount]
@onready var required: Array[Label] = [%OreCost, %EssenceCost]
@onready var action: Button = %Action
@onready var equip: Button = %Equip
@onready var change: Button = %Change
@onready var back: Button = %Back
@onready var quiz: Control = %Quiz
@onready var header: QuestionHeader = %Header
@onready var prompt: Label = header.prompt
@onready var progress: Label = %Progress
@onready var answers: Array[Button] = header.answers.buttons
@onready var hammer: TextureRect = %Hammer
@onready var flash: TextureRect = %Flash
@onready var smith: TextureRect = %Smith
@onready var sparks: CPUParticles2D = %Sparks
@onready var panda: MapPanda = %Panda
@onready var area: WalkArea = %Area
@onready var exit: Button = %Exit
@onready var stage: Control = %Stage

# --- State ---

var _grumble_time: float = 4.5
var _line: int = 0
var _reaction: Tween

var question: QuestionPicker.Result
var _recipes: Array[BaseGameData] = []
var _offset: int = 0
var _current: BaseGameData
var _filled: Array[bool] = [false, false]

# --- Lifecycle ---

func _ready() -> void:
	for target: TextureRect in [ring, bench]:
		target.mouse_filter = Control.MOUSE_FILTER_STOP
		target.set_drag_forwarding(Callable(), _can_drop_data, _drop_data)
	hearth.pressed.connect(_on_select)
	change.pressed.connect(_on_select)
	back.pressed.connect(_on_floor)
	exit.pressed.connect(close_dialog.bind({}))
	area.reached.connect(_on_reached)
	area.build(Vector2i(15, 10), preload("res://assets/images/workshop/smithwall.png"),
		preload("res://assets/images/workshop/armory.png"), preload("res://assets/images/workshop/flagstones.png"))
	area.add_place(WalkArea.Place.HEARTH, hearth.texture_normal, Vector2(-3, -4), 4.8)
	area.add_place(WalkArea.Place.COAL, preload("res://assets/images/workshop/coal.png"), Vector2(-6, -1), 1.46)
	area.add_place(WalkArea.Place.ANVIL, preload("res://assets/images/workshop/anvil.png"), Vector2(4, -2), 2.3)
	area.add_place(WalkArea.Place.SMITH, smith.texture, Vector2(1, -4), 2.4)
	area.add_place(WalkArea.Place.CHEST, PandaCamp.CHEST, Vector2(-4, 3), 2.3)
	area.prop(PandaCamp.STAND, Vector2(4, 2.8), 2.85)
	area.add_place(WalkArea.Place.MAGIC, PandaCamp.AMULET, Vector2(4, 3), 2.25, 0.56)
	area.add_place(WalkArea.Place.ORE, preload("res://assets/images/workshop/ore.png"), Vector2(-11, 3), 2)
	area.add_place(WalkArea.Place.ESSENCE, preload("res://assets/images/workshop/essence.png"), Vector2(11, 3), 2.1)
	area.add_place(WalkArea.Place.HAMMER, hammer.texture, Vector2(11, -7), 2.3, 1)
	area.prop(bench.texture, Vector2(11,-7.3), 1.7)
	area.add_place(WalkArea.Place.RECIPES, preload("res://assets/images/places/recipe.png"), Vector2(-11, -7), 2.3, 0.7)
	area.prop(preload("res://assets/images/camp/stand.png"), Vector2(-11,-7.3), 2.9)
	for side: int in [-1, 1]:
		var pile: WalkArea.Place = WalkArea.Place.METALS if side < 0 else WalkArea.Place.INGOTS
		for i: int in 3:
			var ore: Texture2D = preload("res://assets/images/workshop/ore.png")
			var rock: Sprite3D
			if i == 1:
				rock = area.add_place(pile, ore, Vector2(side * 7, -5), 1.8)
			else:
				rock = area.prop(ore, Vector2(side * (6 + i), -4.7), 1.2 + i * 0.18)
			rock.modulate = Crafting.METALS[i]
	area.hang_lamp(Vector2(5.5, -1.5), 3.6, 5.4)
	for side: int in [-1, 1]:
		area.hang_lamp(Vector2(side * 11, -6), 3.8, 5.9)
		area.hang_lamp(Vector2(side * 11, 4), 3.55, 5.8)
	area.enter(Vector2(0, 1))
	previous.pressed.connect(_turn.bind(-1))
	next.pressed.connect(_turn.bind(1))
	for pattern: ForgePattern in patterns:
		pattern.pressed.connect(_on_pattern.bind(pattern))
	for i: int in sockets.size():
		sockets[i].placed.connect(_on_place.bind(i))
	header.answers.set_answer_font(PD.campaign.learning_course.answer_font)
	header.answers.selected.connect(_on_answer)
	header.answers.set_enabled(false)
	action.pressed.connect(_on_action)
	equip.pressed.connect(_on_equip)
	SB.forge_question.connect(_on_question)
	SB.workshop_result.connect(_on_result)
	for part: Control in [bench, ring, change, hammer, flash]:
		part.hide()
	var glow: Tween = create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	glow.tween_property(hearth, "self_modulate", Color(1.35, 1.16, 1.05), 0.6)
	glow.tween_property(hearth, "self_modulate", Color.WHITE, 0.6)


func _process(delta: float) -> void:
	if not stage.visible:
		return
	_grumble_time -= delta
	if _grumble_time < 2.2:
		speech.hide()
	if question != null:
		return
	if _grumble_time <= 0.0:
		var lines: Array[String] = ["Эх, остынет же…", "Усы в горн не суй!", "Опять уголь сырой.", "Ну? Молот тяжёлый!", "Кто мой фартук прожёг?"]
		_grumble(lines[_line])
		_line = (_line + 1) % lines.size()


func _unhandled_key_input(event: InputEvent) -> void:
	if stage.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_floor()
		return
	super._unhandled_key_input(event)


func _exit_tree() -> void:
	if question != null:
		SB.forge_cancelled.emit()


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return selection.visible and data is BaseGameData and data in _recipes


func _drop_data(_at: Vector2, data: Variant) -> void:
	_load_pattern(data as BaseGameData)

# --- Handlers ---

func _on_reached(place: WalkArea.Place) -> void:
	match place:
		WalkArea.Place.DOOR:
			close_dialog({})
		WalkArea.Place.CHEST, WalkArea.Place.MAGIC:
			close_dialog({"equipment": place, "location": area.location})
		WalkArea.Place.COAL:
			area.say(place, "Угли ещё горячие. Положи рецепт на наковальню.")
		WalkArea.Place.METALS, WalkArea.Place.INGOTS:
			area.say(place, "Медь, серебро и мифрил. Руду для следующего ранга смотри в рецепте.")
		WalkArea.Place.SMITH:
			area.talk([
				DialoguePanel.Line.new("Кузнец", "Наконец-то я по эту сторону решётки! Теперь сам решаю, что ковать.", smith.texture),
				DialoguePanel.Line.new("Панда", "А мне дашь попробовать?"),
				DialoguePanel.Line.new("Кузнец", "Клади рецепт на наковальню. Я разогрею металл, а ты берись за молот!", smith.texture),
			])
		WalkArea.Place.HAMMER:
			area.say(place, "Нужно %d ударов. Верный ответ — удар молота!" % Crafting.REQUIRED_HITS)
			area.strike(place)
		WalkArea.Place.ORE, WalkArea.Place.ESSENCE:
			var supplies: PackedStringArray = []
			for key: String in PD.campaign.stock:
				if key.begins_with("ore_" if place == WalkArea.Place.ORE else "essence_") and PD.campaign.stock[key] > 0:
					supplies.append("%s × %d" % [Crafting.label(key), PD.campaign.stock[key]])
			area.say(place, ", ".join(supplies.slice(0, 2)) if not supplies.is_empty() else "Пока пусто. Пора на охоту!")
		_:
			area.hide()
			stage.show()
			back.text = "В кузницу"
			_on_select()


func _on_floor() -> void:
	if question != null:
		SB.forge_cancelled.emit()
		question = null
		_set_quiz(false)
	title.show()
	message.show()
	art.modulate = Color.WHITE
	stage.hide()
	area.resume()

func _on_select() -> void:
	equip.hide()
	hearth.hide()
	speech.hide()
	bench.show()
	selection.show()
	change.hide()
	materials.hide()
	art.hide()
	_recipes.clear()
	for id: String in PD.campaign.recipes + PD.campaign.owned_item_ids + PD.campaign.owned_skill_ids:
		var content: BaseGameData = PD.recipe_content(id)
		if PD.can_forge(content) and content not in _recipes:
			_recipes.append(content)
	title.text = ""
	message.text = ""
	ring.visible = not _recipes.is_empty()
	if _recipes.is_empty():
		message.text = "За рецептом загляни к слону."
	_offset = 0
	_turn(0)


func _on_pattern(pattern: ForgePattern) -> void:
	_load_pattern(pattern.recipe)


func _on_place(index: int) -> void:
	_filled[index] = true
	AM.play_ui_sfx(Constants.Sfx.CONFIRM)
	_refresh()


func _on_action() -> void:
	if _filled.has(false):
		_filled.fill(true)
		_refresh()
	else:
		SB.craft_requested.emit(_current.id)


func _on_equip() -> void:
	var place: WalkArea.Place = WalkArea.Place.CHEST if _current is ItemData else WalkArea.Place.MAGIC
	close_dialog({"equipment": place, "location": area.location, "crafted": _current.id})


func _on_answer(slot: int) -> void:
	var current: QuestionPicker.Result = question
	header.answers.set_enabled(false)
	header.answers.show_answer(slot, slot == current.correct_slot)
	await get_tree().create_timer(0.35).timeout
	if question == current:
		SB.forge_answer.emit(slot)


func _on_question(value: QuestionPicker.Result, hits: int, missed: bool) -> void:
	if question == null:
		_set_quiz(true)
	if question != null and not missed:
		_strike()
	if missed:
		_grumble("Мимо! Береги мои лапы!")
		AM.play_ui_sfx(Constants.Sfx.INCORRECT)
	elif hits > 0:
		_grumble("Ещё раз. Да посильнее!")
	question = value
	materials.hide()
	change.hide()
	title.hide()
	message.hide()
	back.text = "Отменить"
	art.modulate = Color("ffac56") if hits else Color("857b91")
	header.set_prompt(value.question.text)
	progress.text = "%d / %d" % [hits, Crafting.REQUIRED_HITS]
	header.answers.present(value.options)


func _on_result(result: String) -> void:
	if question != null:
		question = null
		_set_quiz(false)
		_strike()
		action.hide()
		title.show()
		message.show()
		change.show()
		equip.text = "Открыть сундук" if _current is ItemData else "Открыть амулет"
		equip.show()
		back.text = "В кузницу"
		art.modulate = Color.WHITE
		title.text = BuildCatalog.entry_from(_current).title
		_grumble("Сойдёт. Только не сломай!")
	message.text = result

# --- Public ---

func set_data(data: Dictionary) -> void:
	if data.has("location"):
		area.arrive(data.location)

# --- Private ---

func _set_quiz(active: bool) -> void:
	quiz.visible = active
	header.answers.set_enabled(false)
	var shift: float = QUIZ_SHIFT if active else -QUIZ_SHIFT
	for part: Control in [ring, art, hammer, flash]:
		part.position.y += shift
	sparks.position.y += shift
	speech.position.y += shift


func _grumble(line: String) -> void:
	_grumble_time = 5.2
	speech.show()
	greeting.text = line
	if _reaction != null:
		_reaction.kill()
	_reaction = create_tween().set_loops(2)
	_reaction.tween_property(smith, "scale:y", 0.95, 0.09)
	_reaction.tween_property(smith, "scale:y", 1.0, 0.15)

func _turn(step: int) -> void:
	_offset += step * patterns.size()
	var count: int = mini(_recipes.size() - _offset, patterns.size())
	for i: int in patterns.size():
		var active: bool = i + _offset < _recipes.size()
		patterns[i].visible = active
		edges[i].visible = active
		captions[i].visible = active
		if active:
			var center: float = 960.0 + (i - (count - 1) * 0.5) * 242
			for element: Control in [patterns[i], edges[i], captions[i]]:
				element.position.x = center - element.size.x * 0.5
			var content: BaseGameData = _recipes[_offset + i]
			var entry: BuildCatalog.Entry = BuildCatalog.entry_from(content)
			patterns[i].recipe = content
			patterns[i].texture_normal = entry.artwork
			patterns[i].self_modulate = entry.tint
			patterns[i].accessibility_name = entry.title
			captions[i].text = ("↑ " if PD.next_rank(content) > 0 else "") + entry.title
	previous.visible = _offset > 0
	next.visible = _offset + patterns.size() < _recipes.size()


func _load_pattern(content: BaseGameData) -> void:
	_current = content
	selection.hide()
	materials.show()
	action.show()
	change.show()
	var entry: BuildCatalog.Entry = BuildCatalog.entry_from(content)
	art.texture = entry.artwork
	art.self_modulate = entry.tint
	art.show()
	title.text = entry.title
	var rank: int = PD.next_rank(content)
	if rank > 0:
		title.text += " → " + Crafting.RANKS[rank]
	_filled.fill(false)
	_refresh()


func _refresh() -> void:
	var rank: int = PD.next_rank(_current)
	var region: int = Crafting.source_region(_current, rank)
	var costs: Dictionary[String, int] = Crafting.cost(_current, rank)
	var missing: Array[String] = []
	for i: int in 2:
		var key: String = costs.keys()[i]
		var count: int = PD.campaign.stock.get(key, 0)
		var enough: bool = count >= costs[key]
		var material: String = Crafting.label(key)
		sources[i].self_modulate = Crafting.COLORS[region % 5] if i else Crafting.METALS[floori(region / 5.0)]
		sockets[i].self_modulate = sources[i].self_modulate
		if not enough:
			missing.append("%s × %d" % [material, costs[key] - count])
		stock[i].text = "× %d" % count
		stock[i].visible = not _filled[i]
		sources[i].visible = not _filled[i]
		required[i].text = "%s × %d" % [material.replace(" эссенция ", "\nэссенция "), costs[key]]
		sockets[i].available = enough and not _filled[i]
		sources[i].available = sockets[i].available
		sockets[i].modulate.a = 1.0 if _filled[i] else 0.3
		sources[i].modulate.a = 1.0 if sources[i].available else 0.5
	action.disabled = not missing.is_empty()
	action.text = "Заполнить" if _filled.has(false) else ("Улучшить" if rank else "Ковать")
	var bonus: String = Crafting.upgrade_hint(_current, rank) if rank else ""
	if action.disabled:
		message.text = "%s: %s" % [PD.campaign.zone_by_id(Crafting.REGIONS[region]).display_name, ", ".join(missing)]
		if rank:
			message.text += "\n" + bonus
	elif rank:
		message.text = bonus
	else:
		message.text = ""


func _strike() -> void:
	AM.play_ui_sfx(Constants.Sfx.HIT)
	panda.rig.strike()
	hammer.show()
	hammer.rotation = 0.3
	var swing: Tween = create_tween()
	swing.tween_property(hammer, "rotation", -1.12, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	swing.parallel().tween_property(smith, "rotation", -0.15, 0.13)
	swing.tween_callback(flash.show)
	swing.tween_callback(sparks.restart)
	swing.tween_property(flash, "scale", Vector2.ONE * 1.75, 0.19).from(Vector2.ONE * 0.2)
	swing.parallel().tween_property(smith, "rotation", 0.0, 0.19)
	swing.parallel().tween_property(hammer, "rotation", 0.12, 0.19)
	swing.tween_callback(flash.hide)
	swing.tween_callback(hammer.hide)
