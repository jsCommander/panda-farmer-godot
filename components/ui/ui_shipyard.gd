extends Control

# --- Constants ---

const BOARDS: Texture2D = preload("res://assets/images/shipyard/boards.png")
const PET_ROOM: Texture2D = preload("res://assets/images/ship/cabin.png")
const STALL: Texture2D = preload("res://assets/images/shipyard/stall.png")
const SMITHY: Texture2D = preload("res://assets/images/shipyard/smithy.png")

# --- Signals ---

signal returned
signal changed

# --- @onready ---

@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var vessel: TextureRect = %Vessel
@onready var breach: TextureButton = %Breach
@onready var hold: TextureButton = %Hold
@onready var kennel: TextureButton = %Kennel
@onready var cargo: TextureButton = %Cargo
@onready var hint: Label = %Hint
@onready var price: Label = %Price
@onready var back: Button = %Return
@onready var glint: TextureRect = %Glint
@onready var sparks: CPUParticles2D = %Sparks

# --- State ---

var _level: int
var _clock: float = 0.0
var _selected: bool = false
var _target: TextureButton

# --- Lifecycle ---

func _ready() -> void:
	back.pressed.connect(returned.emit)
	breach.pressed.connect(_on_room.bind(breach))
	hold.pressed.connect(_on_room.bind(hold))
	kennel.pressed.connect(_on_room.bind(kennel))
	cargo.set_drag_forwarding(_drag_cargo, Callable(), Callable())
	for room: TextureButton in [breach, hold, kennel]:
		room.set_drag_forwarding(Callable(), _can_place.bind(room), _place)
	cargo.pressed.connect(_on_pick)
	SB.ship_upgrade_result.connect(_on_result)


func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta / Engine.time_scale
	vessel.rotation = sin(_clock * 1.5) * 0.014
	vessel.position.y = 4.0 + sin(_clock * 2.3) * 6.0
	glint.rotation = _clock
	glint.scale = Vector2.ONE * (1.0 + 0.23 * sin(5.0 * _clock))
	if cargo.visible:
		cargo.rotation = sin(4.0 * _clock) * (0.12 if _selected else 0.05)

# --- Handlers ---

func _on_pick() -> void:
	if not cargo.visible:
		return
	_selected = true
	hint.text = "Нажми на пробоину." if _level == 0 else "Нажми на среднюю решётку, чтобы построить комнату питомцев."


func _on_room(room: TextureButton) -> void:
	if room == _target and _selected:
		_install()
	elif room == breach and _level > 0:
		hint.text = "Пробоина заделана. Слева — лавка."
	elif room == hold and _level == 0:
		hint.text = "Сначала заделаем пробоину. Кузнец плавать не умеет!"
	elif room == hold:
		hint.text = "Кузница справа. Кузнец ждёт тебя внутри." if PD.campaign.smith_rescued else "Спаси кузнеца в Живом лесу."
	else:
		_instructions()


func _on_result(message: String) -> void:
	if not visible:
		return
	if PD.campaign.ship_level == _level:
		hint.text = message
		return
	var room: TextureButton = _target
	_refresh()
	changed.emit()
	sparks.position = room.position + room.size * 0.5
	sparks.restart()
	room.scale = Vector2.ONE * 0.55
	create_tween().set_ignore_time_scale(true).tween_property(room, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	hint.text = message
	if room == breach and not PD.campaign.smith_rescued:
		hint.text += " Осталось спасти кузнеца."

# --- Public ---

func present() -> void:
	show()
	_refresh()
	_instructions()

# --- Private ---

func _refresh() -> void:
	_level = PD.campaign.ship_level
	_selected = false
	cargo.visible = _level < CampaignData.MAX_SHIP_LEVEL and (_level > 0 or PD.campaign.merchant_rescued)
	cargo.texture_normal = BOARDS
	cargo.accessibility_name = "Доски" if _level == 0 else "Материалы для постройки"
	price.visible = _level > 0 and cargo.visible
	if price.visible:
		var need: Vector3i = CampaignData.PET_ROOM_COST
		var stock: Dictionary[String, int] = PD.campaign.stock
		var ore: int = 0
		var essence: int = 0
		for key: String in stock:
			if key.begins_with("ore_"):
				ore += stock[key]
			elif key.begins_with("essence_"):
				essence += stock[key]
		price.text = "Дерево  %d/%d\nРуда  %d/%d\nЭссенции  %d/%d" % [stock.get("wood", 0), need.x, ore, need.y, essence, need.z]
		var cost: Dictionary[String, int] = PD.campaign.refit_materials()
		var list: PackedStringArray = []
		for key: String in cost:
			list.append("%s × %d" % [Crafting.label(key), cost[key]])
		cargo.tooltip_text = "\n".join(list)
	if PD.campaign.has_cabin(CampaignData.Cabin.SHOP):
		breach.texture_normal = STALL
		breach.accessibility_name = "Лавка"
	if PD.campaign.has_cabin(CampaignData.Cabin.FORGE):
		hold.texture_normal = SMITHY
		hold.accessibility_name = "Кузница"
	kennel.visible = _level > 0
	if PD.campaign.has_cabin(CampaignData.Cabin.PETS):
		kennel.texture_normal = PET_ROOM
		kennel.accessibility_name = "Комната питомцев"
	_target = breach if _level == 0 else kennel
	glint.visible = cargo.visible
	glint.position = _target.position + Vector2(_target.size.x * 0.79, -22)


func _instructions() -> void:
	match _level:
		0:
			hint.text = "Перетащи доски на пробоину. Починим корабль и восстановим лавку с кузницей!" if cargo.visible else \
				"Нужны доски. Росток отметил в журнале, где их искать."
		_:
			hint.text = _next_step()


func _next_step() -> String:
	if _level == CampaignData.REPAIRED_SHIP_LEVEL:
		return "Перетащи материалы на среднюю решётку для комнаты питомцев."
	return "Все каюты построены."


func _install() -> void:
	_selected = false
	SB.ship_upgrade_requested.emit(_level)


func _drag_cargo(_point: Vector2) -> TextureButton:
	_selected = false
	var preview: Control = Control.new()
	var item: TextureRect = TextureRect.new()
	item.texture = cargo.texture_normal
	item.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	item.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	item.size = cargo.size
	item.position = -item.size * 0.5
	preview.add_child(item)
	cargo.set_drag_preview(preview)
	return cargo


func _can_place(_point: Vector2, data: Variant, room: TextureButton) -> bool:
	return data == cargo and room == _target and cargo.visible


func _place(_point: Vector2, _data: Variant) -> void:
	_install()
