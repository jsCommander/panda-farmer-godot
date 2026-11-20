class_name SaveUtils extends RefCounted

# --- Public ---

static func safe_int(value: Variant, fallback: int, minimum: int, maximum: int) -> int:
	if value is int:
		return clampi(value, minimum, maximum)
	if value is float and is_finite(value):
		return int(clampf(value, minimum, maximum))
	return fallback


static func known_ids(value: Variant, valid_ids: Array) -> Array[String]:
	var result: Array[String] = []
	if value is Array:
		for id: Variant in value:
			if id is String and valid_ids.has(id) and not result.has(id):
				result.append(id)
	return result


static func slot_assignments(value: Variant, key: String) -> Dictionary[String, String]:
	var result: Dictionary[String, String] = {}
	if value is Array:
		for entry: Variant in value:
			if entry is Dictionary and entry.get("slot_id") is String and entry.get(key) is String:
				result[entry.slot_id] = entry[key]
	return result


static func dictionary(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}
