class_name ItemBudget extends RefCounted

# --- Public ---

func limit(item: ItemData) -> int:
	return Constants.ITEM_BUDGETS[item.rarity]


func cost(item: ItemData) -> int:
	return item.price


func validate_item(item: ItemData) -> PackedStringArray:
	var points: int = cost(item)
	var budget: int = limit(item)
	if points > budget:
		return ["%s (%s) costs %d points; %s budget is %d." % [
			item.id, item.resource_path, points, Constants.RARITY_NAMES[item.rarity], budget]]
	return []
