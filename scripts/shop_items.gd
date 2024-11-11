extends Resource

class_name ShopItems

@export var items: Array[Item]: set = set_items, get = get_items

var sorted_items: Array[Item] = []
var items_dict: Dictionary = {}

func set_items(_items: Array[Item]) -> void:
	sorted_items = _sort_items_by_price(_items)
	for item in sorted_items:
		items_dict[item.id] = item

func get_items() -> Array[Item]:
	return sorted_items

func get_item(id: String) -> Item:
	return items_dict[id]

func _sort_items_by_price(_items: Array[Item]) -> Array[Item]:
	var _sorted_items = _items.duplicate()
	_sorted_items.sort_custom(func(a: Item, b: Item): return a.price < b.price)

	return _sorted_items
