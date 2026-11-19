class_name PlayerStats extends Resource

# --- State ---

var values: Array[StatData] = []

# --- Public ---

func value(id: String) -> int:
	for stat: StatData in values:
		if stat.id == id:
			return stat.value
	return 0


func update(base: Array[StatData], slots: Array[EquipmentSlotData], items: Dictionary[String, ItemData]) -> void:
	values = EquipmentUtils.calculate_stats(base, slots, items)
	emit_changed()
