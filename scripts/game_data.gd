extends Resource

class_name GameData

static var save_version = 1
static var data_path := "user://game_data.tres"

@export var current_save_version = 1
@export var star_count: int = 0
@export var unblocked_items: Dictionary = {}
@export var hand_item: Item = null

signal star_count_changed(star_count: int)
signal hand_item_changed(item: Item)

static func save(data: GameData):
	data.current_save_version = save_version
	ResourceSaver.save(data, data_path)

static func load() -> GameData:
	var old_game_data: GameData = ResourceLoader.load(data_path)

	if old_game_data == null or old_game_data.current_save_version != save_version:
		return GameData.new()
	else:
		return old_game_data

func increment_star_count(count: int):
	star_count += count
	star_count_changed.emit(star_count)

func buy_item(item: Item):
	if (star_count < item.price):
		return
	
	increment_star_count(-item.price)
	unblocked_items[item.id] = true
	set_hand_item(item)

func can_buy_item(item: Item) -> bool:
	return star_count >= item.price

func set_hand_item(item: Item):
	hand_item = item
	hand_item_changed.emit(item)

func is_item_unblocked(item: Item) -> bool:
	return unblocked_items.has(item.id)
