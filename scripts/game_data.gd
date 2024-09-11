extends Resource

class_name GameDataResource

@export var star_count: int = 0
@export var unblocked_items: Dictionary = {}
@export var hand_item: Item = null

signal star_count_changed(star_count: int)
signal hand_item_changed(item: Item)

func increment_star_count(count: int):
	star_count += count
	star_count_changed.emit(star_count)

func buy_item(item: Item):
	assert(star_count >= item.price, "Not enough stars to buy item")
	
	increment_star_count(-item.price)
	unblocked_items[item.id] = true
	set_hand_item(item)

func set_hand_item(item: Item):
	hand_item = item
	hand_item_changed.emit(item)

func is_item_unblocked(item: Item) -> bool:
	return unblocked_items.has(item.id)
