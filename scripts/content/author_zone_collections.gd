extends SceneTree

# --- Constants ---

const BLUEPRINT: String = "res://docs/art/zone_collections.json"
const ZONE_IDS: Array[String] = ["robots", "ocean", "space", "necropolis"]
const SKILL_ART: String = "res://assets/battle/icons/" + "skills"
const HAND_DESCRIPTIONS: Array[String] = [
	"Сила для физического удара и приёмов, плюс постоянная защита.",
	"Магия для снарядов, заклинаний, щитов и периодического урона.",
	"Магия для периодического урона и заклинаний; без классовых ограничений.",
	"Призыв усиливает только единственного питомца и его временный баф."
]

# --- State ---

var _errors: int = 0

# --- Lifecycle ---

func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("--test-profile"):
		push_error("Content authoring requires -- --test-profile.")
		quit(1)
		return
	_author.call_deferred()

# --- Private ---

func _author() -> void:
	var blueprint: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BLUEPRINT))
	var campaign: CampaignData = load("res://game_data/campaign/main_campaign.tres")
	var heavy: SkillEffectData = load("res://game_data/skill_effect/common/heavy_strike.tres")
	var wave: SkillEffectData = load("res://game_data/skill_effect/common/magic_wave.tres")
	var poison: SkillEffectData = load("res://game_data/skill_effect/common/caustic_poison.tres")
	var defense: SkillEffectData = load("res://game_data/skill_effect/common/defense_down.tres")
	var outgoing: SkillEffectData = load("res://game_data/skill_effect/common/outgoing_down.tres")
	var finisher: SkillEffectData = load("res://game_data/skill_effect/common/piercing_finisher.tres")
	var mass_poison: SkillEffectData = load("res://game_data/skill_effect/common/mass_poison.tres")
	var shield: SkillEffectData = load("res://game_data/skill_effect/common/magic_guard.tres")
	var pet_buff: SkillEffectData = load("res://game_data/skill_effect/common/pet_empowerment.tres")
	var chain: SkillEffectData = _effect("distributed_magic_budget", SkillEffectData.Kind.DAMAGE,
		SkillEffectData.Target.DISTRIBUTED_OPPONENTS, 2, 0, Constants.CombatStat.MAGIC, 2.0)
	var hit: SkillEffectData = _effect("measured_physical_hit", SkillEffectData.Kind.DAMAGE,
		SkillEffectData.Target.OPPONENT, 1, 0, Constants.CombatStat.STRENGTH, 1.0)
	var mass_vulnerability: SkillEffectData = _effect("mass_dot_vulnerability", SkillEffectData.Kind.MODIFY_STAT,
		SkillEffectData.Target.ALL_OPPONENTS, 1, 1, Constants.CombatStat.NONE, 0.0, Constants.CombatStat.DOT_VULNERABILITY)
	mass_vulnerability.modifier_sign = 1
	_save_new(mass_vulnerability, "res://game_data/skill_effect/common/mass_dot_vulnerability.tres")
	var mass_outgoing: SkillEffectData = _effect("mass_outgoing_down", SkillEffectData.Kind.MODIFY_STAT,
		SkillEffectData.Target.ALL_OPPONENTS, 1, 1, Constants.CombatStat.NONE, 0.0, Constants.CombatStat.OUTGOING_DAMAGE)
	var mass_defense: SkillEffectData = _effect("mass_defense_down", SkillEffectData.Kind.MODIFY_STAT,
		SkillEffectData.Target.ALL_OPPONENTS, 1, 1, Constants.CombatStat.NONE, 0.0, Constants.CombatStat.DEFENSE)
	var exploiting: SkillEffectData = _effect("exploit_debuffs", SkillEffectData.Kind.DAMAGE,
		SkillEffectData.Target.OPPONENT, 3, 0, Constants.CombatStat.STRENGTH, 4.0)
	exploiting.damage_per_debuff = 1
	_save_new(exploiting, "res://game_data/skill_effect/common/exploit_debuffs.tres")
	for zone_index: int in ZONE_IDS.size():
		var id: String = ZONE_IDS[zone_index]
		var data: Dictionary = blueprint[id]
		var items: Array[CosmeticData] = _items(id, data, zone_index)
		var pet: PetData = _pet(id, data, zone_index)
		var summon: SkillEffectData = SkillEffectData.new()
		summon.id = "summon_" + id
		summon.display_name = "Призыв и развитие питомца"
		summon.kind = SkillEffectData.Kind.SUMMON
		summon.target = SkillEffectData.Target.SELF
		summon.pet = pet
		var summon_path: String = "res://game_data/skill_effect/%s/summon.tres" % id
		if ResourceLoader.exists(summon_path):
			summon = load(summon_path)
			if OS.get_cmdline_user_args().has("--normalize-references"):
				summon.pet = pet
				_save(summon, summon_path)
		else:
			_save_new(summon, summon_path)
		var effects: Array[Array] = [[heavy], [chain if zone_index == 0 else wave],
			[poison, outgoing if zone_index in [1, 3] else defense], [summon],
			[finisher], [wave, shield], [mass_poison, outgoing], [pet_buff]]
		if zone_index == 0:
			effects[6] = [poison, mass_vulnerability, mass_outgoing]
		elif zone_index == 1:
			effects[6] = [mass_poison, defense]
		elif zone_index == 2:
			effects[6] = [poison, mass_vulnerability, mass_outgoing]
		else:
			effects[0] = [hit, defense]
			effects[4] = [exploiting]
			effects[6] = [poison, mass_vulnerability, mass_defense]
		var skills: Array[SkillData] = _skills(id, data, effects)
		var zone: ZoneData = campaign.zones[zone_index + 1]
		for index: int in zone.levels.size():
			var level: CampaignLevelData = zone.levels[index]
			if not level.rewards.is_empty() and not OS.get_cmdline_user_args().has("--normalize-references"):
				continue
			level.rewards.clear()
			var item_reward: ContentRewardData = ContentRewardData.new()
			item_reward.content = items[index]
			item_reward.stars = 2
			level.rewards.append(item_reward)
			var reward_skills: Array[SkillData] = []
			reward_skills.append(skills[index] if index < 4 else skills[index + 1])
			if index == 4:
				reward_skills = [skills[4]]
			elif index == 5:
				reward_skills = [skills[5], skills[6]]
			for skill: SkillData in reward_skills:
				var skill_reward: ContentRewardData = ContentRewardData.new()
				skill_reward.content = skill
				skill_reward.stars = 3
				level.rewards.append(skill_reward)
			_save(level, level.resource_path)
	await create_timer(0.15).timeout
	print("Location collection authoring: %d errors" % _errors)
	quit(0 if _errors == 0 else 1)


func _items(zone: String, data: Dictionary, tier: int) -> Array[CosmeticData]:
	var result: Array[CosmeticData] = []
	for index: int in data.equipment.size():
		var row: Array = data.equipment[index]
		var path: String = "res://game_data/cosmetic/items/%s/%s.tres" % [zone, row[0]]
		if ResourceLoader.exists(path):
			result.append(load(path))
			continue
		var item: CosmeticData = CosmeticData.new()
		item.id = zone + "_" + str(row[0])
		item.display_name = row[1]
		item.slot = Constants.CosmeticSlot.HAND if index < 4 else Constants.CosmeticSlot.HEAD
		item.price = 100 + tier * 50 + index * 10
		item.texture = load("res://assets/images/items/%s/%s.png" % [zone, row[0]])
		item.health_bonus = 1 + tier
		if index in [0, 4]:
			item.attack_bonus = 2 + tier if index == 0 else 1 + tier
			item.defense_bonus = 1 + tier
		elif index in [1, 2, 5]:
			item.magic_bonus = 2 + tier + int(index == 2)
		else:
			item.summoning_bonus = 2 + tier
			item.defense_bonus = int(index == 6)
		item.description = HAND_DESCRIPTIONS[index] if index < 4 else "Головной убор без классовых ограничений. Можно сочетать с любым оружием и навыками."
		item.item_scale = Vector2.ONE * (0.65 if index < 4 else 0.85)
		item.offset = Vector2(-80, -140) if index < 4 else Vector2(0, -30)
		item.rotation_degrees = -93.0 if index < 4 else 0.0
		item.hide_ears = index in [4, 6]
		_save_new(item, path)
		result.append(item)
	return result


func _pet(zone: String, data: Dictionary, tier: int) -> PetData:
	var path: String = "res://game_data/pet/%s/pet.tres" % zone
	if ResourceLoader.exists(path):
		return load(path)
	var pet: PetData = PetData.new()
	pet.id = zone + "_pet"
	pet.display_name = data.pet[0]
	for index: int in 3:
		var actor: CombatantData = CombatantData.new()
		actor.id = "%s_pet_form_%d" % [zone, index + 1]
		actor.display_name = data.pet[index]
		actor.texture = load("res://assets/battle/pets/%s/form_%d.png" % [zone, index + 1])
		actor.rig_scene = load("res://components/rigs/illustrated_rig.tscn")
		actor.attack = index + 1 + tier
		actor.max_health = index + 3
		actor.skills = [load("res://game_data/skill/basic_attack.tres")]
		pet.forms.append(actor)
	_save_new(pet, path)
	return pet


func _skills(zone: String, data: Dictionary, effects: Array[Array]) -> Array[SkillData]:
	var result: Array[SkillData] = []
	for index: int in data.skills.size():
		var row: Array = data.skills[index]
		var path: String = "res://game_data/skill/%s/%s.tres" % [zone, row[0]]
		if ResourceLoader.exists(path):
			var existing: SkillData = load(path)
			if OS.get_cmdline_user_args().has("--normalize-references"):
				existing.effects.assign(effects[index])
				_save(existing, path)
			result.append(existing)
			continue
		var skill: SkillData = SkillData.new()
		skill.id = zone + "_" + str(row[0])
		skill.display_name = row[1]
		skill.icon_texture = load(SKILL_ART.path_join(zone).path_join(str(row[0]) + ".png"))
		skill.color = Color(data.color[0], data.color[1], data.color[2])
		skill.slot = load("res://game_data/skill/slots/%s.tres" % ("attack" if index < 4 else "ultimate"))
		skill.effects.assign(effects[index])
		skill.visual = Constants.SkillVisual.POISON if index in [2, 6] else Constants.SkillVisual.LIGHTNING
		if index in [3, 7]:
			skill.visual = Constants.SkillVisual.RENEWAL
		skill.price = 100 + index * 15 + ZONE_IDS.find(zone) * 50
		skill.target_rule = Constants.TargetRule.HIGHEST_HEALTH if index in [0, 4] else Constants.TargetRule.FIRST_ALIVE
		if index == 2:
			skill.target_rule = Constants.TargetRule.UNAFFLICTED
		if index == 3:
			skill.description = "Один питомец: %s → %s → %s. Смена формы восстанавливает здоровье; на третьей форме навык только лечит. Враги сначала атакуют питомца." % [data.pet[0], data.pet[1], data.pet[2]]
		elif index == 7:
			skill.description = "На четыре ответа усиливает текущего питомца от призыва. Не вызывает нового и не меняет форму."
		else:
			skill.description = SkillText.behavior(skill)
		_save_new(skill, path)
		for error: String in skill.validate():
			_errors += 1
			push_error(error)
		result.append(skill)
	return result


func _effect(id: String, kind: SkillEffectData.Kind, target: SkillEffectData.Target, power: int,
		duration: int, stat: Constants.CombatStat, scaling: float,
		modified: Constants.CombatStat = Constants.CombatStat.NONE) -> SkillEffectData:
	var path: String = "res://game_data/skill_effect/common/%s.tres" % id
	if ResourceLoader.exists(path):
		return load(path)
	var effect: SkillEffectData = SkillEffectData.new()
	effect.id = id
	effect.display_name = "Изменение " + SkillText.stat_name(modified) if kind == SkillEffectData.Kind.MODIFY_STAT else "Масштабируемый урон"
	effect.kind = kind
	effect.target = target
	effect.power = power
	effect.duration = duration
	effect.scaling_stat = stat
	effect.scaling = scaling
	effect.modified_stat = modified
	# Two effects receive their final specialized parameters before saving above.
	if id not in ["mass_dot_vulnerability", "exploit_debuffs"]:
		_save_new(effect, path)
	return effect


func _save_new(resource: Resource, path: String) -> void:
	if ResourceLoader.exists(path):
		return
	_save(resource, path)


func _save(resource: Resource, path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var error: Error = ResourceSaver.save(resource, path, ResourceSaver.FLAG_CHANGE_PATH)
	if error != OK:
		_errors += 1
		push_error("Cannot save %s: %s" % [path, error_string(error)])
	else:
		resource.take_over_path(path)
