extends Resource

class_name ShopItems

@export var items: Array[Item]: set = set_items, get = get_items

var sorted_items: Array[Item]

func set_items(items: Array[Item]) -> void:
	sorted_items = _sort_items_by_price(items)

func get_items() -> Array[Item]:
	return sorted_items

func get_item(id: String) -> Item:
	var index = sorted_items.find(func(item: Item): return item.id == id)
	return sorted_items[index]

func _sort_items_by_price(items: Array[Item]) -> Array[Item]:
	var sorted_items = items.duplicate()
	sorted_items.sort_custom(func(a: Item, b: Item): return a.price < b.price)

	return sorted_items
