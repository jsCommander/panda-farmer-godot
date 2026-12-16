extends BaseDialog

# --- Constants ---

const GEAR_ART: Array[Texture2D] = [
	null,
	preload("res://assets/images/items/forest/rootbreaker.png"),
	preload("res://assets/images/items/forest/thicket_staff.png"),
]

# --- @onready ---

@onready var fields: VBoxContainer = %Fields
@onready var header: Label = %Header
@onready var save: Button = %Save
@onready var back: Button = %Back

# --- State ---

var _slots: Array[OptionButton] = []
var _formation: Array[int] = []
var _gear: int = 0
var _preview: TextureRect

# --- Lifecycle ---

func _ready() -> void:
	save.pressed.connect(_on_save_pressed)
	back.pressed.connect(func() -> void: close_dialog({}))


# --- Handlers ---

func _on_save_pressed() -> void:
	close_dialog({"formation": _formation, "gear": _gear})


func _on_slot_selected(choice: int, slot: int) -> void:
	var kind: int = choice - 1
	if kind >= 0:
		var previous: int = _formation.find(kind)
		if previous >= 0 and previous != slot:
			_formation[previous] = -1
			_slots[previous].select(0)
	_formation[slot] = kind
	save.disabled = _formation.count(-1) == _formation.size()


func _on_gear_selected(gear: int) -> void:
	_gear = gear
	_preview.texture = GEAR_ART[gear]


# --- Public ---

func set_data(data: Dictionary) -> void:
	_formation.assign(data["formation"])
	_gear = data["gear"]
	if data["inventory"]:
		header.text = "Инвентарь панды"
		_preview = TextureRect.new()
		_preview.custom_minimum_size = Vector2(0, 130)
		_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		fields.add_child(_preview)
		var gear: OptionButton = _option()
		for name_text: String in ForestTrial.GEAR_NAMES:
			gear.add_item(name_text)
		gear.select(_gear)
		_on_gear_selected(_gear)
		gear.item_selected.connect(_on_gear_selected)
		return
	header.text = "Собрать отряд"
	for slot: int in range(_formation.size()):
		if slot % 2 == 0:
			var label: Label = Label.new()
			label.text = "Передний ряд" if slot == 0 else "Задний ряд"
			fields.add_child(label)
		var option: OptionButton = _option()
		option.add_item("Свободное место")
		for kind: int in range(ForestTrial.NAMES.size()):
			option.add_item("%s · %s" % [ForestTrial.NAMES[kind], ForestTrial.ROLES[kind]])
		option.select(_formation[slot] + 1)
		option.item_selected.connect(_on_slot_selected.bind(slot))
		_slots.append(option)


# --- Private ---

func _option() -> OptionButton:
	var option: OptionButton = OptionButton.new()
	option.custom_minimum_size.y = 63.0
	fields.add_child(option)
	return option
