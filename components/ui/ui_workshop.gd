class_name Workshop extends BaseDialog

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
@onready var leave: Button = %Leave
@onready var hint: Label = %Hint
@onready var speech: TextureRect = %Speech
@onready var area: WalkArea = %Area
@onready var exit: Button = %Exit

# --- State ---

var recipe_ids: Array[String] = []
var _index: int

# --- Lifecycle ---

func _ready() -> void:
	back.pressed.connect(_on_back)
	leave.pressed.connect(_on_floor)
	exit.pressed.connect(close_dialog.bind({}))
	area.reached.connect(_on_reached)
	area.build(Vector2i(15, 10), preload("res://assets/images/workshop/shopwall.png"),
		preload("res://assets/images/workshop/apothecary.png"))
	area.mat(preload("res://assets/images/workshop/runner.png"), Vector2(0, 3), Vector2(5, 9))
	area.mat(preload("res://assets/images/workshop/runner.png"), Vector2(0, -7), Vector2(3.2, 6))
	for side: int in [-1, 1]:
		for i: int in 3:
			var herbs: Sprite3D = area.prop(preload("res://assets/images/workshop/herbs.png"),
				Vector2(side * 15.45, i * 4 - 5), 1.9, 1.35)
			herbs.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			herbs.rotation.y = -side * PI / 2
	area.add_place(WalkArea.Place.SHELF, preload("res://assets/images/places/bookcase.png"), Vector2(-4, -3), 4.3)
	area.add_place(WalkArea.Place.COUNTER, preload("res://assets/images/workshop/counter.png"), Vector2(3, -3), 1.7)
	area.add_place(WalkArea.Place.MERCHANT, preload("res://assets/images/places/hustler.png"), Vector2(3, -4), 2.85)
	area.add_place(WalkArea.Place.POTION, preload("res://assets/images/workshop/essence.png"), Vector2(-11, 4), 2.1, 0.8)
	area.add_place(WalkArea.Place.ORE, preload("res://assets/images/workshop/ore.png"), Vector2(11, 4), 1.8, 0.7)
	area.add_place(WalkArea.Place.CHEST, preload("res://assets/images/camp/chest.png"), Vector2(11, -7), 2.3)
	area.add_place(WalkArea.Place.MAGIC, preload("res://assets/images/camp/amulet.png"), Vector2(-11, -7), 2.4, 0.65)
	for point: Vector2 in [Vector2(-11,4), Vector2(11,4), Vector2(-11,-7)]:
		area.prop(preload("res://assets/images/workshop/counter.png"), point - Vector2(0,0.4), 1.3)
	area.hang_lamp(Vector2(-5.9, -1.6), 3.45, 6.5)
	area.hang_lamp(Vector2(4.7, -1.8), 3.5, 6.7)
	for side: int in [-1, 1]:
		area.hang_lamp(Vector2(side * 11, 5), 3.6, 5.2)
		area.hang_lamp(Vector2(side * 9, -8), 3.7, 5.6)
	area.enter(Vector2(0, 1))
	shelf.selected.connect(_on_selected)
	shelf.inspecting.connect(_on_inspecting)
	previous.pressed.connect(_turn.bind(-1))
	next.pressed.connect(_turn.bind(1))
	action.pressed.connect(_on_action)
	SB.workshop_result.connect(_on_result)
	var breathe: Tween = create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	breathe.tween_property(host, "position:y", host.position.y - 12, 0.95)
	breathe.tween_property(host, "position:y", host.position.y, 0.95)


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
			area.hide()
			_on_back()
		WalkArea.Place.MERCHANT:
			area.say(place, "Чувак, не хочешь немного магии?")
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
	if recipe_ids[_index] in PD.campaign.recipes:
		sparkles.restart()
	var nod: Tween = create_tween().set_trans(Tween.TRANS_SINE)
	nod.tween_property(host, "rotation", -0.09, 0.16)
	nod.tween_property(host, "rotation", 0.0, 0.24)
	_refresh()
	message.text = result

# --- Public ---

func set_data(data: Dictionary) -> void:
	var zone: ZoneData = data.zone
	recipe_ids.assign(Crafting.SKILLS[zone.id] + Crafting.ITEMS[zone.id])
	var entries: Array[BuildCatalog.Entry] = []
	for id: String in recipe_ids:
		entries.append(BuildCatalog.entry_from(PD.recipe_content(id)))
	shelf.arrange(entries)
	for i: int in mini(6, entries.size()):
		var point: Vector2 = Vector2(-5.1 + (i % 3) * 1.1, -2.83)
		var lift: float = 2.1 if i < 3 else 0.55
		area.stock_shelf(preload("res://assets/images/places/recipe.png"), point, 1.13, lift, false)
		area.stock_shelf(entries[i].artwork, point, 0.56, lift + 0.28, true)
	back.text = "К полкам"
	_on_floor()

# --- Private ---

func _turn(step: int) -> void:
	_index = posmod(_index + step, recipe_ids.size())
	_refresh()


func _refresh() -> void:
	var content: BaseGameData = PD.recipe_content(recipe_ids[_index])
	var entry: BuildCatalog.Entry = BuildCatalog.entry_from(content)
	title.text = entry.title
	art.texture = entry.artwork
	art.self_modulate = entry.tint
	description.text = (content as SkillData).description if content is SkillData else (content as ItemData).description
	previous.visible = recipe_ids.size() > 1
	next.visible = previous.visible
	wallet.text = str(PD.player.money)
	wallet.accessibility_name = "Монеты: " + wallet.text
	var costs: Dictionary[String, int] = Crafting.cost(content, 0)
	var region: int = Crafting.source_region(content, 0)
	ore_icon.self_modulate = Crafting.METALS[floori(region / 5.0)]
	essence_icon.self_modulate = Crafting.COLORS[region % 5]
	var keys: Array[String] = costs.keys()
	ore.text = "%s × %d" % [Crafting.label(keys[0]), costs[keys[0]]]
	essence.text = "%s × %d" % [Crafting.label(keys[1]).replace(" эссенция ", "\nэссенция "), costs[keys[1]]]
	if content is ItemData:
		description.text = Crafting.item_hint(content) + "\n" + content.description
	var owned: bool = Crafting.owned(content, PD.campaign)
	var known: bool = content.id in PD.campaign.recipes
	action.visible = not owned and not known
	message.text = ""
	if owned:
		message.text = "Уже в снаряжении"
	elif known:
		message.text = "Рецепт уже в кузнице"
	else:
		action.text = "Купить за %d" % Crafting.price(content)
		action.disabled = PD.player.money < Crafting.price(content)
		if action.disabled:
			message.text = "Не хватает %d монет. Победи монстров." % (Crafting.price(content) - PD.player.money)
