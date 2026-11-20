class_name PlayerData extends CharacterData

# --- Exports ---

@export_range(0, 2000000000) var money: int = 0
@export var equipment_slots: Array[EquipmentSlotData] = []
@export var skill_slots: Array[SkillSlotData] = []


# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = super.validate()
	var ids: Dictionary[String, bool] = {}
	if money < 0:
		errors.append("Player money must be nonnegative.")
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
		if not slot.accepts(slot.skill):
			errors.append("Skill does not fit slot: " + slot.id)
	return errors


func create_state() -> PlayerData:
	var result: PlayerData = duplicate()
	result.equipment_slots = []
	result.skill_slots = []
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
	for slot: SkillSlotData in skill_slots:
		if slot.skill != null and slot.skill.id == id:
			return true
	return false


func serialize() -> Dictionary:
	var equipment: Array[Dictionary] = []
	for slot: EquipmentSlotData in equipment_slots:
		equipment.append({"slot_id": slot.id, "item_id": slot.item_id})
	var skills: Array[Dictionary] = []
	for slot: SkillSlotData in skill_slots:
		skills.append({"slot_id": slot.id, "skill_id": slot.skill.id if slot.skill != null else ""})
	return {"money": money, "equipment_slots": equipment, "skill_slots": skills}


func restore(data: Dictionary, campaign: CampaignData, items: Dictionary[String, ItemData],
		skills: Dictionary[String, SkillData]) -> void:
	money = ProfileUtils.safe_int(data.get("money"), money, 0, Constants.MAX_MONEY)
	var assignments: Dictionary[String, String] = ProfileUtils.slot_assignments(data.get("equipment_slots"), "item_id")
	for slot: EquipmentSlotData in equipment_slots:
		var id: String = assignments.get(slot.id, slot.item_id)
		slot.item_id = id if items.has(id) and campaign.owned_item_ids.has(id) and items[id].slot == slot.kind else ""
	assignments = ProfileUtils.slot_assignments(data.get("skill_slots"), "skill_id")
	for slot: SkillSlotData in skill_slots:
		var fallback: String = slot.skill.id if slot.skill != null else ""
		var id: String = assignments.get(slot.id, fallback)
		if id.is_empty():
			slot.skill = null
		elif skills.has(id) and campaign.owned_skill_ids.has(id) and slot.accepts(skills[id]):
			slot.skill = skills[id]
		elif slot.skill == null or not campaign.owned_skill_ids.has(slot.skill.id) or not slot.accepts(slot.skill):
			slot.skill = null
