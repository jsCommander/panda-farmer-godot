class_name PlayerData extends CharacterData

# --- Exports ---

@export_range(0, 2000000000) var money: int = 0
@export var equipment_slots: Array[EquipmentSlotData] = []
@export var skill_slots: Array[SkillSlotData] = []

# --- State ---

var question_progress: Dictionary[String, QuestionProgress] = {}
var topic_last_practiced_at: Dictionary[String, int] = {}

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
	result.set_learning_progress(learning_snapshot())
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
	var saved_questions: Dictionary = {}
	for question_id: String in question_progress:
		saved_questions[question_id] = question_progress[question_id].serialize()
	return {"money": money, "equipment_slots": equipment, "skill_slots": skills,
		"question_progress": saved_questions, "topic_last_practiced_at": topic_last_practiced_at.duplicate()}


func learning_snapshot() -> Dictionary:
	var result: Dictionary[String, QuestionProgress] = {}
	for question_id: String in question_progress:
		result[question_id] = question_progress[question_id].copy()
	return {"question_progress": result, "topic_last_practiced_at": topic_last_practiced_at.duplicate()}


func set_learning_progress(progress: Dictionary) -> void:
	var questions: Dictionary[String, QuestionProgress] = {}
	questions.assign(progress.get("question_progress", {}))
	var updated: Dictionary[String, QuestionProgress] = {}
	for question_id: String in questions:
		updated[question_id] = questions[question_id].copy()
	question_progress = updated
	var practiced_at: Dictionary[String, int] = {}
	practiced_at.assign(progress.get("topic_last_practiced_at", {}))
	topic_last_practiced_at = practiced_at


func restore(data: Dictionary, campaign: CampaignData, items: Dictionary[String, ItemData],
		skills: Dictionary[String, SkillData]) -> void:
	money = SaveUtils.safe_int(data.get("money"), money, 0, Constants.MAX_MONEY)
	_restore_learning(data)
	var assignments: Dictionary[String, String] = SaveUtils.slot_assignments(data.get("equipment_slots"), "item_id")
	for slot: EquipmentSlotData in equipment_slots:
		var id: String = assignments.get(slot.id, slot.item_id)
		slot.item_id = id if items.has(id) and campaign.owned_item_ids.has(id) and items[id].slot == slot.kind else ""
	assignments = SaveUtils.slot_assignments(data.get("skill_slots"), "skill_id")
	var moved: Array[SkillData] = []
	for slot: SkillSlotData in skill_slots:
		var fallback: String = slot.skill.id if slot.skill != null else ""
		var id: String = assignments.get(slot.id, fallback)
		if id.is_empty():
			slot.skill = null
			continue
		if skills.has(id) and campaign.owned_skill_ids.has(id):
			if slot.accepts(skills[id]):
				slot.skill = skills[id]
				continue
			moved.append(skills[id])
		if slot.skill != null and (not campaign.owned_skill_ids.has(slot.skill.id) or not slot.accepts(slot.skill)):
			slot.skill = null
	# Keep explicit assignments, including empty slots; only fill unspecified slots.
	for skill: SkillData in moved:
		for slot: SkillSlotData in skill_slots:
			if not assignments.has(slot.id) and slot.accepts(skill):
				slot.skill = skill
				assignments[slot.id] = skill.id
				break

# --- Private ---

func _restore_learning(data: Dictionary) -> void:
	question_progress.clear()
	topic_last_practiced_at.clear()
	var saved_questions: Dictionary = SaveUtils.dictionary(data.get("question_progress"))
	for question_id: Variant in saved_questions:
		if question_id is not String or question_id.is_empty() or question_id.length() > 100:
			continue
		if saved_questions[question_id] is not Dictionary:
			continue
		var progress: QuestionProgress = QuestionProgress.new()
		progress.restore(saved_questions[question_id])
		question_progress[question_id] = progress
	var saved_topics: Dictionary = SaveUtils.dictionary(data.get("topic_last_practiced_at"))
	for topic_id: Variant in saved_topics:
		if topic_id is String and not topic_id.is_empty() and topic_id.length() <= 100:
			topic_last_practiced_at[topic_id] = SaveUtils.safe_int(saved_topics[topic_id], 0, 0, QuestionProgress.MAX_TIMESTAMP)
