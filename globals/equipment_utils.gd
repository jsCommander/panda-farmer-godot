class_name EquipmentUtils extends RefCounted

# --- Public ---


static func calculate_stats(base: Array[StatData], slots: Array[EquipmentSlotData],
		items: Dictionary[String, ItemData]) -> Array[StatData]:
	var result: Array[StatData] = []
	for source: StatData in base:
		var stat: StatData = source.duplicate()
		for slot: EquipmentSlotData in slots:
			var item: ItemData = items.get(slot.item_id)
			if item != null and item.slot == slot.kind:
				stat.value += item_bonus(item, stat.id)
		result.append(stat)
	return result


static func item_bonus(item: ItemData, stat_id: String) -> int:
	match stat_id:
		"max_health":
			return item.health_bonus
		"strength":
			return item.strength_bonus
		"defense":
			return item.defense_bonus
		"magic":
			return item.magic_bonus
		"summoning":
			return item.summoning_bonus
	return 0


static func defense(player: PlayerData, items: Dictionary[String, ItemData]) -> int:
	return bonus(player, items, "defense")


static func bonus(player: PlayerData, items: Dictionary[String, ItemData], stat_id: String) -> int:
	var total: int = 0
	for slot: EquipmentSlotData in player.equipment_slots:
		var item: ItemData = items.get(slot.item_id)
		if item != null and item.slot == slot.kind:
			total += item_bonus(item, stat_id)
	return total
