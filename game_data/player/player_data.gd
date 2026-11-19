class_name PlayerData extends Resource

# --- Exports ---

@export_range(0, 2000000000) var money: int = 0
@export var base_stats: Array[StatData] = []
@export var equipment_slots: Array[EquipmentSlotData] = []
@export var skill_slots: Array[SkillSlotData] = []
@export var basic_attack_id: String = "basic_attack"

# --- State ---

var stats: PlayerStats = PlayerStats.new()


# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	var ids: Dictionary[String, bool] = {}
	for stat: StatData in base_stats:
		if stat == null or not Constants.STAT_IDS.has(stat.id) or ids.has(stat.id) or stat.value < 0:
			errors.append("Player needs unique, valid base stats.")
			continue
		ids[stat.id] = true
	for id: String in Constants.STAT_IDS:
		if not ids.has(id):
			errors.append("Missing player stat: " + id)
	if base_value("max_health") < 1 or base_value("strength") < 1 or money < 0:
		errors.append("Player needs positive health/strength and nonnegative money.")
	ids.clear()
	for slot: EquipmentSlotData in equipment_slots:
		if slot == null or slot.id.is_empty() or ids.has(slot.id) or not Constants.EquipmentSlotKind.values().has(slot.kind):
			errors.append("Player needs unique, valid equipment slots.")
			continue
		ids[slot.id] = true
	ids.clear()
	for slot: SkillSlotData in skill_slots:
		if slot == null or slot.id.is_empty() or ids.has(slot.id):
			errors.append("Player needs unique skill slot ids.")
			continue
		ids[slot.id] = true
		errors.append_array(slot.validate())
	return errors


func base_value(id: String) -> int:
	for stat: StatData in base_stats:
		if stat.id == id:
			return stat.value
	return 0


func create_state() -> PlayerData:
	var result: PlayerData = PlayerData.new()
	result.money = money
	result.basic_attack_id = basic_attack_id
	for stat: StatData in base_stats:
		result.base_stats.append(stat.duplicate())
	for slot: EquipmentSlotData in equipment_slots:
		result.equipment_slots.append(slot.duplicate())
	for slot: SkillSlotData in skill_slots:
		# Rules/budget are immutable content; only the slot's assignment is live state.
		result.skill_slots.append(slot.duplicate())
	return result


func equipment_slot(id: String) -> EquipmentSlotData:
	for slot: EquipmentSlotData in equipment_slots:
		if slot.id == id:
			return slot
	return null


func equipment_slot_for_kind(kind: int) -> EquipmentSlotData:
	for slot: EquipmentSlotData in equipment_slots:
		if slot.kind == kind:
			return slot
	return null


func skill_slot(id: String) -> SkillSlotData:
	for slot: SkillSlotData in skill_slots:
		if slot.id == id:
			return slot
	return null


func equipped_items() -> Dictionary[int, String]:
	var result: Dictionary[int, String] = {}
	for slot: EquipmentSlotData in equipment_slots:
		if not slot.item_id.is_empty():
			result[slot.kind] = slot.item_id
	return result


func is_item_equipped(id: String) -> bool:
	for slot: EquipmentSlotData in equipment_slots:
		if slot.item_id == id:
			return true
	return false


func is_skill_equipped(id: String) -> bool:
	if basic_attack_id == id:
		return true
	for slot: SkillSlotData in skill_slots:
		if slot.skill_id == id:
			return true
	return false


func serialize() -> Dictionary:
	var equipment: Array[Dictionary] = []
	for slot: EquipmentSlotData in equipment_slots:
		equipment.append({"slot_id": slot.id, "item_id": slot.item_id})
	var skills: Array[Dictionary] = []
	for slot: SkillSlotData in skill_slots:
		skills.append({"slot_id": slot.id, "skill_id": slot.skill_id})
	return {"money": money, "equipment_slots": equipment, "skill_slots": skills,
		"basic_attack_id": basic_attack_id}


func restore(data: Dictionary, campaign: CampaignData, items: Dictionary[String, ItemData],
		skills: Dictionary[String, SkillData]) -> void:
	money = ProfileUtils.safe_int(data.get("money"), money, 0, 2_000_000_000)
	var assignments: Dictionary[String, String] = ProfileUtils.slot_assignments(data.get("equipment_slots"), "item_id")
	for slot: EquipmentSlotData in equipment_slots:
		var id: String = assignments.get(slot.id, slot.item_id)
		slot.item_id = id if items.has(id) and campaign.owned_item_ids.has(id) and items[id].slot == slot.kind else ""
	assignments = ProfileUtils.slot_assignments(data.get("skill_slots"), "skill_id")
	for slot: SkillSlotData in skill_slots:
		var id: String = assignments.get(slot.id, slot.skill_id)
		if id.is_empty():
			slot.skill_id = ""
		elif skills.has(id) and campaign.owned_skill_ids.has(id) and skills[id].slot != null and skills[id].slot.kind == slot.kind:
			slot.skill_id = id
		elif not skills.has(slot.skill_id) or not campaign.owned_skill_ids.has(slot.skill_id) or skills[slot.skill_id].slot == null or skills[slot.skill_id].slot.kind != slot.kind:
			slot.skill_id = ""
	var attack: Variant = data.get("basic_attack_id", basic_attack_id)
	if attack is String and skills.has(attack) and skills[attack].ordinary_attack and campaign.owned_skill_ids.has(attack):
		basic_attack_id = attack
	stats.update(base_stats, equipment_slots, items)
