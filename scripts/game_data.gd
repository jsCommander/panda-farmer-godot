extends Resource

class_name GameData

static var save_version = 5
static var data_path := "user://game_data.tres"

@export var current_save_version = 1
@export var star_count: int = 0
@export var bought_items: Dictionary = {}
@export var hand_item: Item = null

signal star_count_changed(star_count: int)
signal item_equiped(item: Item)
signal item_bought(item: Item)

static func save(data: GameData):
	data.current_save_version = save_version
	ResourceSaver.save(data, data_path)

static func load() -> GameData:
	var old_game_data: GameData = ResourceLoader.load(data_path)

	if old_game_data == null or old_game_data.current_save_version != save_version:
		return GameData.new()
	else:
		return old_game_data

func add_to_star_count(count: int):
	star_count += count
	star_count_changed.emit(star_count)

func buy_item(item: Item):
	Logger.log("GameData", "Buying item: %s" % item.id)
	if (star_count < item.price):
		Logger.log("GameData", "Not enough stars to buy item: %s" % item.id)
		return
	
	add_to_star_count(-item.price)
	bought_items[item.id] = true
	equip_item(item)
	item_bought.emit(item)
	Logger.log("GameData", "Item bought: %s" % item.id)

func can_buy_item(item: Item) -> bool:
	if is_item_bought(item):
		return false

	return star_count >= item.price

func equip_item(item: Item):
	hand_item = item
	item_equiped.emit(item)
	Logger.log("GameData", "Hand item changed: %s" % item.name)

func is_item_bought(item: Item) -> bool:
	return bought_items.has(item.id)

func is_equiped_item(item: Item) -> bool:
	if hand_item and hand_item.id == item.id:
		return true

	return false
