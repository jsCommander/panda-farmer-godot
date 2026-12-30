class_name Workshop extends BaseDialog

# --- Constants ---

const SHELF_SIZE: int = 10
const RACKS: Array[Vector2] = [
	Vector2(-4, -3), Vector2(-10, -3), Vector2(11, -3),
	Vector2(-5, -8), Vector2(0, -8), Vector2(5, -8),
	Vector2(-5, 4), Vector2(5, 4), Vector2(-10, 4), Vector2(10, 4),
]

# --- @onready ---

@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var host: TextureRect = %Host
@onready var sparkles: CPUParticles2D = %Sparkles
@onready var title: Label = %Title
@onready var art: TextureRect = %Art
@onready var message: Label = %Message
@onready var description: Label = %Description
@onready var action: Button = %Action
@onready var back: Button = %Back
@onready var previous: Button = %Previous
@onready var next: Button = %Next
@onready var wallet: Label = %Wallet
@onready var ore: Label = %OreCost
@onready var essence: Label = %EssenceCost
@onready var ore_icon: TextureRect = %OreSlot
@onready var essence_icon: TextureRect = %EssenceSlot
@onready var shelf: RecipeShelf = %Shelf
@onready var stage: Control = %Stage
@onready var paper: TextureRect = %Paper
@onready var leave: Button = %Leave
@onready var hint: Label = %Hint
@onready var speech: TextureRect = %Speech
@onready var area: WalkArea = %Area
@onready var exit: Button = %Exit

# --- State ---

var recipe_ids: Array[String] = []
var _index: int
var _rack: int = 0

# --- Lifecycle ---

func _ready() -> void:
	back.pressed.connect(_on_back)
	leave.pressed.connect(_on_floor)
	exit.pressed.connect(close_dialog.bind({}))
	area.reached.connect(_on_reached)
	area.build(Vector2i(15, 10), preload("res://assets/images/workshop/shopwall.png"),
		preload("res://assets/images/workshop/apothecary.png"))
	area.mat(preload("res://assets/images/workshop/runner.png"), Vector2(0, 3), Vector2(5, 9))
	for side: int in [-1, 1]:
		for i: int in 3:
			var herbs: Sprite3D = area.prop(preload("res://assets/images/workshop/herbs.png"),
				Vector2(side * 15.45, i * 4 - 5), 1.9, 1.35)
			herbs.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			herbs.rotation.y = -side * PI / 2
	var count: int = maxi(2, ceili(float(PD.player.unlocks.recipes.size()) / SHELF_SIZE))
	for i: int in count:
		area.add_shelf(RACKS[i])
	area.add_place(WalkArea.Place.COUNTER, preload("res://assets/images/workshop/counter.png"), Vector2(3, -3), 1.7)
	area.add_place(WalkArea.Place.MERCHANT, preload("res://assets/images/places/hustler.png"), Vector2(6, -3), 2.85)
	area.add_place(WalkArea.Place.POTION, preload("res://assets/images/workshop/essence.png"), Vector2(-12, 0), 2.1, 0.8)
	area.add_place(WalkArea.Place.ORE, preload("res://assets/images/workshop/ore.png"), Vector2(12, 0), 1.8, 0.7)
	area.add_place(WalkArea.Place.CHEST, preload("res://assets/images/camp/chest.png"), Vector2(11, -7), 2.3)
	area.add_place(WalkArea.Place.MAGIC, preload("res://assets/images/camp/amulet.png"), Vector2(-11, -7), 2.4, 0.65)
	for point: Vector2 in [Vector2(-12,0), Vector2(12,0), Vector2(-11,-7)]:
		area.prop(preload("res://assets/images/workshop/counter.png"), point - Vector2(0,0.4), 1.3)
	area.hang_lamp(Vector2(-5.9, -1.6), 3.45, 6.5)
	area.hang_lamp(Vector2(4.7, -1.8), 3.5, 6.7)
	for side: int in [-1, 1]:
		area.hang_lamp(Vector2(side * 11, 5), 3.6, 5.2)
		area.hang_lamp(Vector2(side * 9, -8), 3.7, 5.6)
	area.enter(Vector2(0, 1))
	shelf.selected.connect(_on_selected)
	shelf.dismissed.connect(_on_floor)
	shelf.inspecting.connect(_on_inspecting)
	previous.pressed.connect(_turn.bind(-1))
	next.pressed.connect(_turn.bind(1))
	action.pressed.connect(_on_action)
	SB.workshop_result.connect(_on_result)
	var breathe: Tween = create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	breathe.tween_property(host, "position:y", host.position.y - 12, 0.95)
	breathe.tween_property(host, "position:y", host.position.y, 0.95)


func _input(event: InputEvent) -> void:
	if not stage.visible or not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not paper.get_global_rect().has_point(event.position):
		get_viewport().set_input_as_handled()
		_on_back()


func _unhandled_key_input(event: InputEvent) -> void:
	if shelf.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_floor()
		return
	if stage.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_back()
		return
	super._unhandled_key_input(event)

# --- Handlers ---

func _on_reached(place: WalkArea.Place) -> void:
	match place:
		WalkArea.Place.DOOR:
			close_dialog({})
		WalkArea.Place.SHELF, WalkArea.Place.COUNTER:
			_rack = area.shelf_index if place == WalkArea.Place.SHELF else _first_stocked_rack()
			_show_rack()
			if recipe_ids.is_empty():
				area.say(place, "Здесь пока нет свитков.")
				return
			area.hide()
			_on_back()
		WalkArea.Place.MERCHANT:
			area.talk([
				DialoguePanel.Line.new("Торговец", "Привози находки с островов, а я подготовлю новые рецепты!", host.texture),
				DialoguePanel.Line.new("Панда", "А где у тебя свитки?"),
				DialoguePanel.Line.new("Торговец", "На стеллажах. Выбирай свиток и неси его кузнецу.", host.texture),
			])
		WalkArea.Place.POTION:
			area.say(place, "Эссенция задаёт стихию. За ней охоться на монстров.")
		WalkArea.Place.ORE:
			area.say(place, "Медь, серебро, мифрил. Чем выше ранг, тем ценнее нужна руда.")
		WalkArea.Place.CHEST:
			area.say(place, "У тебя %d монет. Выбери свиток на полке." % PD.player.money)
		WalkArea.Place.MAGIC:
			area.say(place, "Камни для амулета куёт кузнец. Принеси ему свиток.")


func _on_floor() -> void:
	shelf.hide()
	stage.hide()
	area.resume()

func _on_back() -> void:
	stage.hide()
	shelf.show()
	_on_inspecting("")


func _on_selected(index: int) -> void:
	_index = index
	shelf.hide()
	stage.show()
	_refresh()


func _on_inspecting(text: String) -> void:
	hint.text = text
	speech.visible = not text.is_empty()


func _on_action() -> void:
	SB.recipe_requested.emit(recipe_ids[_index])


func _on_result(result: String) -> void:
	if not stage.visible:
		return
	if recipe_ids[_index] in PD.campaign.recipes:
		sparkles.global_position = art.get_global_rect().get_center()
		sparkles.restart()
		_restock()
		if recipe_ids.is_empty():
			_on_floor()
			area.say(WalkArea.Place.SHELF, "Последний свиток с этой полки — твой!")
		else:
			_on_back()
			_on_inspecting(result)
		return
	var nod: Tween = create_tween().set_trans(Tween.TRANS_SINE)
	nod.tween_property(host, "rotation", -0.09, 0.16)
	nod.tween_property(host, "rotation", 0.0, 0.24)
	_refresh()
	message.text = result

# --- Public ---

func set_data(_data: Dictionary) -> void:
	var fresh: Array[String] = []
	for id: String in PD.available_recipes():
		if id not in PD.campaign.announced_recipes:
			fresh.append(id)
	_rack = _first_stocked_rack()
	_restock()
	back.text = "К полкам"
	_on_floor()
	if not fresh.is_empty():
		_announce.call_deferred(fresh.size())

# --- Private ---

func _announce(count: int) -> void:
	var greeting: String = "Дружище, у нас новые рецепты! Я разложил свитки на полках. Новинок: %d." % count
	await area.talk([DialoguePanel.Line.new("Торговец", greeting, host.texture)])
	SB.recipes_announced.emit()


func _first_stocked_rack() -> int:
	var available: Array[String] = PD.available_recipes()
	return 0 if available.is_empty() else PD.player.unlocks.recipes.find(available[0]) / SHELF_SIZE


func _show_rack() -> void:
	recipe_ids.clear()
	var available: Array[String] = PD.available_recipes()
	var entries: Array[BuildCatalog.Entry] = []
	for id: String in PD.player.unlocks.recipes.slice(_rack * SHELF_SIZE, (_rack + 1) * SHELF_SIZE):
		if id not in available:
			continue
		recipe_ids.append(id)
		entries.append(BuildCatalog.entry_from(PD.recipe_content(id)))
	shelf.arrange(entries)


func _restock() -> void:
	area.clear_shelf()
	var available: Array[String] = PD.available_recipes()
	var catalog: Array[String] = PD.player.unlocks.recipes
	for index: int in catalog.size():
		var id: String = catalog[index]
		if id not in available:
			continue
		var rack: int = index / SHELF_SIZE
		var slot: int = index % SHELF_SIZE
		var entry: BuildCatalog.Entry = BuildCatalog.entry_from(PD.recipe_content(id))
		var center: Vector2 = Vector2((slot % 5 - 2) * 0.72, 2.67 if slot < 5 else 1.12)
		area.stock_shelf(preload("res://assets/images/places/recipe.png"), center, 0.98, false, Color.WHITE, rack)
		area.stock_shelf(entry.artwork, center, 0.48, true, entry.tint, rack)
	_show_rack()

func _turn(step: int) -> void:
	_index = posmod(_index + step, recipe_ids.size())
	_refresh()


func _refresh() -> void:
	var content: BaseGameData = PD.recipe_content(recipe_ids[_index])
	var entry: BuildCatalog.Entry = BuildCatalog.entry_from(content)
	title.text = entry.title
	art.texture = entry.artwork
	art.self_modulate = entry.tint
	if content is SkillData:
		description.text = "%s · %s" % [SkillText.element_name(content), content.description]
	previous.visible = recipe_ids.size() > 1
	next.visible = previous.visible
	wallet.text = str(PD.player.money)
	wallet.accessibility_name = "Монеты: " + wallet.text
	var costs: Dictionary[String, int] = Crafting.cost(content, 0)
	var source_region: int = Crafting.source_region(content, 0)
	ore_icon.self_modulate = Crafting.METALS[floori(source_region / 5.0)]
	essence_icon.self_modulate = Crafting.COLORS[source_region % 5]
	var keys: Array[String] = costs.keys()
	ore.text = "%s × %d" % [Crafting.label(keys[0]), costs[keys[0]]]
	essence.text = "%s × %d" % [Crafting.label(keys[1]).replace(" эссенция ", "\nэссенция "), costs[keys[1]]]
	if content is ItemData:
		description.text = Crafting.item_hint(content) + "\n" + content.description
	message.text = ""
	action.text = "Купить за %d" % Crafting.price(content)
	action.disabled = PD.player.money < Crafting.price(content)
	if action.disabled:
		message.text = "Не хватает %d монет. Победи монстров." % (Crafting.price(content) - PD.player.money)
