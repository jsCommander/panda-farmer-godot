class_name CampaignData extends BaseGameData

# --- Exports ---

@export var title: String
@export var zones: Array[ZoneData] = []
@export var skill_slots: Array[SkillSlotData] = []
@export var default_skills: Array[SkillData] = []
@export_range(0, 10000) var starting_coins: int = 0


# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if zones.is_empty():
		errors.append("Campaign must contain zones.")
	var ids: Dictionary[String, bool] = {}
	var level_ids: Dictionary[String, bool] = {}
	var available_stars: int = 0
	var previous_gate: int = 0
	for zone: ZoneData in zones:
		if zone == null or zone.id.is_empty() or zone.encounter == null:
			errors.append("Zone requires an id and encounter.")
			continue
		if ids.has(zone.id):
			errors.append("Duplicate zone: %s" % zone.id)
		ids[zone.id] = true
		if zone.required_stars < previous_gate or zone.required_stars > available_stars:
			errors.append("Zone star gate must increase and be reachable: %s" % zone.id)
		previous_gate = zone.required_stars
		available_stars += zone.levels.size() * 3
		errors.append_array(zone.encounter.validate())
		if zone.levels.is_empty():
			errors.append("Zone requires levels: %s" % zone.id)
		for level: CampaignLevelData in zone.levels:
			if level == null or level.id.is_empty() or level.encounter == null:
				errors.append("Level requires an id and encounter.")
				continue
			if level_ids.has(level.id):
				errors.append("Duplicate level: %s" % level.id)
			level_ids[level.id] = true
			if level.display_name.is_empty() or level.topic_tag.is_empty():
				errors.append("Level needs a title and topic: %s" % level.id)
			if level.is_boss and level.boss_phases.is_empty() and (level.boss_texture == null or level.boss_target_rig == null):
				errors.append("Boss needs a body and target rig: %s" % level.id)
			if level.is_boss and (level.boss_combatant == null or level.boss_combatant.id != level.id):
				errors.append("Boss needs its own combatant resource: %s" % level.id)
			var battle: BattleData = level.create_encounter()
			# Boss parts have their own authored roster, not the ordinary enemy count.
			if level.is_boss and level.boss_phases.is_empty() and (battle.boss_enemies.is_empty()
					or level.boss_target_textures.size() != battle.boss_enemies.size()
					or level.boss_target_textures.has(null)):
				errors.append("Boss needs artwork for each target: %s" % level.id)
			errors.append_array(battle.validate())
	if skill_slots.size() != 3 or default_skills.size() != 3:
		errors.append("Campaign needs three skill slots.")
	for index: int in skill_slots.size():
		if skill_slots[index] == null or skill_slots[index].kind != index:
			errors.append("Slots must be attack, support, ultimate.")
		else:
			errors.append_array(skill_slots[index].validate())
	for index: int in default_skills.size():
		var skill: SkillData = default_skills[index]
		if skill == null or skill.slot == null or skill.slot.kind != index or skill.price != 0:
			errors.append("Default skill is missing.")
		else:
			errors.append_array(skill.validate())
	return errors


func all_levels() -> Array[CampaignLevelData]:
	var result: Array[CampaignLevelData] = []
	for zone: ZoneData in zones:
		result.append_array(zone.levels)
	return result
