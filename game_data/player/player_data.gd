class_name PlayerData extends CharacterData

class Unlocks extends RefCounted:
	# --- Constants ---

	const CREW: Array[String] = ["merchant", "smith", "trainer"]

	# --- State ---

	var ship_level: int = 0
	var characters: Array[String] = []
	var recipes: Array[String] = []

	# --- Public ---

	func copy() -> Unlocks:
		var result: Unlocks = Unlocks.new()
		result.ship_level = ship_level
		result.characters = characters.duplicate()
		result.recipes = recipes.duplicate()
		return result


	func set_character(id: String, active: bool) -> void:
		if not active:
			characters.erase(id)
		elif id not in characters:
			characters.append(id)


	func add_recipes(ids: Array[String]) -> void:
		for id: String in ids:
			if id not in recipes:
				recipes.append(id)


	func serialize() -> Dictionary:
		return {"ship_level": ship_level, "characters": characters.duplicate(), "recipes": recipes.duplicate()}

# --- Constants ---

const TWIG: ItemData = preload("res://game_data/player/twig.tres")

# --- Exports ---

@export_range(0, 2000000000) var money: int = 0
@export var equipment_slots: Array[EquipmentSlotData] = []
@export var skill_slots: Array[SkillSlotData] = []

# --- State ---

var question_progress: Dictionary[String, QuestionProgress] = {}
var completed_blocks: int = 0
var topic_last_practiced_at: Dictionary[String, int] = {}
var equipment_experience: Dictionary[String, int] = {}
var skill_experience: Dictionary[String, int] = {}
var forge_ranks: Dictionary[String, int] = {}
var unlocks: Unlocks = Unlocks.new()

# --- Public ---

func create_state() -> PlayerData:
	var result: PlayerData = duplicate()
	result.equipment_slots = []
	result.skill_slots = []
	result.set_learning_progress(learning_snapshot())
	result.equipment_experience = equipment_experience.duplicate()
	result.skill_experience = skill_experience.duplicate()
	result.forge_ranks = forge_ranks.duplicate()
	result.unlocks = unlocks.copy()
	for slot: EquipmentSlotData in equipment_slots:
		result.equipment_slots.append(slot.duplicate())
	for slot: SkillSlotData in skill_slots:
		# Rules/budget are immutable content; only the slot's assignment is live state.
		result.skill_slots.append(slot.duplicate())
	return result


func equipment_slot(slot_id: String) -> EquipmentSlotData:
	for slot: EquipmentSlotData in equipment_slots:
		if slot.id == slot_id:
			return slot
	return null


func equipment_slot_for_kind(kind: int) -> EquipmentSlotData:
	for slot: EquipmentSlotData in equipment_slots:
		if slot.kind == kind:
			return slot
	return null


func skill_slot(slot_id: String) -> SkillSlotData:
	for slot: SkillSlotData in skill_slots:
		if slot.id == slot_id:
			return slot
	return null


func equipped_items() -> Dictionary[int, String]:
	var result: Dictionary[int, String] = {}
	for slot: EquipmentSlotData in equipment_slots:
		if not slot.item_id.is_empty():
			result[slot.kind] = slot.item_id
	return result


func is_item_equipped(item_id: String) -> bool:
	for slot: EquipmentSlotData in equipment_slots:
		if slot.item_id == item_id:
			return true
	return false


func is_skill_equipped(skill_id: String) -> bool:
	for slot: SkillSlotData in skill_slots:
		if slot.skill != null and slot.skill.id == skill_id:
			return true
	return false


func weapon_attack(items: Dictionary) -> SkillData:
	var hand: EquipmentSlotData = equipment_slot_for_kind(Constants.EquipmentSlotKind.HAND)
	var weapon: ItemData = items.get(hand.item_id)
	return weapon.basic_attack if weapon != null else TWIG.basic_attack


func affinity(element: int, items: Dictionary) -> int:
	var total: int = 0
	for slot: EquipmentSlotData in equipment_slots:
		var item: ItemData = items.get(slot.item_id)
		if item != null and Crafting.affinity(item) == element:
			total += Crafting.points(item)
	for slot: SkillSlotData in skill_slots:
		if slot.skill != null and not slot.skill.has_pet() and slot.skill.element == element:
			total += 1
	return mini(10, total)


func combat_skill(skill: SkillData, items: Dictionary) -> SkillData:
	var base: SkillData = skill.at_level(skill_level(skill))
	if skill.has_pet() or not skill.is_equippable():
		return base
	return base.forged(forge_ranks.get(skill.id, 0), affinity(skill.element, items))


func forged_item(item: ItemData) -> ItemData:
	var rank: int = forge_ranks.get(item.id, 0)
	if rank == 0:
		return item
	var result: ItemData = item.duplicate()
	if item.magic_bonus > item.strength_bonus:
		result.magic_bonus += rank
	else:
		result.strength_bonus += rank
	return result


func equipment_level(item_id: String) -> int:
	return ProgressionUtils.level_from_experience(equipment_experience.get(item_id, 0), Constants.EQUIPMENT_LEVEL_XP)


func skill_level(skill: SkillData) -> int:
	return ProgressionUtils.level_from_experience(skill_experience.get(skill.id, 0), skill.experience_per_level())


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
	var result: Dictionary = {"money": money, "equipment_slots": equipment, "skill_slots": skills,
		"question_progress": saved_questions, "topic_last_practiced_at": topic_last_practiced_at.duplicate()}
	result["forge_ranks"] = forge_ranks.duplicate()
	result["unlocks"] = unlocks.serialize()
	result["completed_blocks"] = completed_blocks
	if not equipment_experience.is_empty():
		result["equipment_experience"] = equipment_experience.duplicate()
	if not skill_experience.is_empty():
		result["skill_experience"] = skill_experience.duplicate()
	return result


func learning_snapshot() -> Dictionary:
	var result: Dictionary[String, QuestionProgress] = {}
	for question_id: String in question_progress:
		result[question_id] = question_progress[question_id].copy()
	return {"question_progress": result, "topic_last_practiced_at": topic_last_practiced_at.duplicate(),
		"completed_blocks": completed_blocks}


func set_learning_progress(progress: Dictionary) -> void:
	completed_blocks = progress.get("completed_blocks", 0)
	var questions: Dictionary[String, QuestionProgress] = {}
	questions.assign(progress.get("question_progress", {}))
	var updated: Dictionary[String, QuestionProgress] = {}
	for question_id: String in questions:
		updated[question_id] = questions[question_id].copy()
	question_progress = updated
	var practiced_at: Dictionary[String, int] = {}
	practiced_at.assign(progress.get("topic_last_practiced_at", {}))
	topic_last_practiced_at = practiced_at


func equipped_resources(items: Dictionary) -> Dictionary[String, ItemData]:
	var result: Dictionary[String, ItemData] = {}
	for slot: EquipmentSlotData in equipment_slots:
		var item: ItemData = items.get(slot.item_id) as ItemData
		if item != null:
			result[item.id] = item
	return result


func restore(data: Dictionary, campaign: CampaignData, items: Dictionary, skills: Dictionary) -> void:
	unlocks = campaign.unlocks
	if data.has("unlocks"):
		var saved: Dictionary = SaveUtils.dictionary(data.unlocks)
		unlocks.ship_level = SaveUtils.safe_int(saved.get("ship_level"), 0, 0, CampaignData.MAX_SHIP_LEVEL)
		unlocks.characters = SaveUtils.known_ids(saved.get("characters"), Unlocks.CREW)
		unlocks.recipes = SaveUtils.known_ids(saved.get("recipes"), Crafting.all_recipes())
	else:
		# В старых профилях ассортимент определяли по уже посещённым островам.
		for id: String in campaign.visited_zone_ids:
			if id in Crafting.SKILLS:
				unlocks.add_recipes(Crafting.recipes_for(id))
	money = SaveUtils.safe_int(data.get("money"), money, 0, Constants.MAX_MONEY)
	_restore_learning(data)
	forge_ranks.clear()
	var ranks: Dictionary = SaveUtils.dictionary(data.get("forge_ranks"))
	for id: String in ranks:
		if id in campaign.owned_skill_ids or id in campaign.owned_item_ids:
			var content: BaseGameData = items.get(id, skills.get(id))
			if Crafting.upgradable(content):
				forge_ranks[id] = SaveUtils.safe_int(ranks[id], 0, 0, Crafting.MAX_RANK)
	var library: Dictionary = SaveUtils.dictionary(data.get("time_library"))
	equipment_experience.clear()
	var experience: Dictionary = SaveUtils.dictionary(data.get("equipment_experience", library.get("equipment_experience")))
	for item_id: Variant in experience:
		if item_id is not String or not campaign.owned_item_ids.has(item_id):
			continue
		var item: ItemData = items.get(item_id) as ItemData
		if item != null and item.earns_experience:
			equipment_experience[item_id] = SaveUtils.safe_int(experience[item_id], 0, 0, Constants.MAX_PROGRESSION_COUNTER)
	skill_experience.clear()
	experience = SaveUtils.dictionary(data.get("skill_experience", library.get("skill_experience")))
	for skill_id: Variant in experience:
		if skill_id is not String:
			continue
		var skill: SkillData = skills.get(skill_id) as SkillData
		if skill != null and skill.can_upgrade and (skill.ordinary_attack or campaign.owned_skill_ids.has(skill_id)):
			skill_experience[skill_id] = SaveUtils.safe_int(experience[skill_id], 0, 0, Constants.MAX_PROGRESSION_COUNTER)
	var assignments: Dictionary[String, String] = SaveUtils.slot_assignments(data.get("equipment_slots"), "item_id")
	for slot: EquipmentSlotData in equipment_slots:
		var item_id: String = assignments.get(slot.id, slot.item_id)
		var item: ItemData = items.get(item_id) as ItemData if campaign.owned_item_ids.has(item_id) else null
		slot.item_id = item_id if item != null and item.slot == slot.kind else ""
	assignments = SaveUtils.slot_assignments(data.get("skill_slots"), "skill_id")
	var moved: Array[SkillData] = []
	for slot: SkillSlotData in skill_slots:
		var fallback: String = slot.skill.id if slot.skill != null else ""
		var skill_id: String = assignments.get(slot.id, fallback)
		if skill_id.is_empty():
			slot.skill = null
			continue
		var skill: SkillData = skills.get(skill_id) as SkillData if campaign.owned_skill_ids.has(skill_id) else null
		if skill != null:
			if slot.accepts(skill):
				slot.skill = skill
				continue
			moved.append(skill)
		if slot.skill != null and (not campaign.owned_skill_ids.has(slot.skill.id) or not slot.accepts(slot.skill)):
			slot.skill = null
	# Keep explicit assignments, including empty slots; only fill unspecified slots.
	for skill: SkillData in moved:
		for slot: SkillSlotData in skill_slots:
			if not assignments.has(slot.id) and slot.accepts(skill):
				slot.skill = skill
				assignments[slot.id] = skill.id
				break
	var assigned: Array[String] = []
	for slot: SkillSlotData in skill_slots:
		if slot.skill == null:
			continue
		if assigned.has(slot.skill.id):
			slot.skill = null
		else:
			assigned.append(slot.skill.id)

# --- Private ---

func _restore_learning(data: Dictionary) -> void:
	completed_blocks = SaveUtils.safe_int(data.get("completed_blocks"), 0, 0, Constants.MAX_PROGRESSION_COUNTER)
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
