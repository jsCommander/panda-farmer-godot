class_name BattleDependencies extends RefCounted

# --- State ---

var paths: Array[String] = []
var skills_start: int
var _actors: Array[EnemyData] = []
var _skills: Array[SkillData] = []
var _pets: Dictionary[SkillData, PetData] = {}
var _seen: Dictionary[String, bool] = {}
var _reward_path: String

# --- Lifecycle ---

func _init(battle: BattleLevelInit) -> void:
	_add(Constants.BATTLE_SCENE)
	for wave: BattleWaveData in battle.content.waves:
		for enemy: EnemyData in wave.enemies:
			_actor(enemy)
	skills_start = paths.size()
	for slot: SkillSlotData in battle.skill_slots:
		if slot.skill != null:
			_skill(slot.skill)
	for item: ItemData.Prepared in battle.items.values():
		_add(item.data.texture_path)
		_add(item.data.particle_texture_path)
	if battle.reward is ItemData:
		_reward_path = (battle.reward as ItemData).texture_path
	elif battle.reward is SkillData:
		_reward_path = (battle.reward as SkillData).icon_texture_path
	_add(_reward_path)
	_add(battle.level.battle_music_path)

# --- Public ---

func bind_resources(battle: BattleLevelInit, loaded: Array[Resource]) -> void:
	assert(loaded.size() == paths.size(), "Load every battle dependency before binding the scene.")
	var resources: Dictionary[String, Resource] = {}
	for index: int in paths.size():
		resources[paths[index]] = loaded[index]
	battle.scene = resources[Constants.BATTLE_SCENE] as PackedScene
	battle.music = resources[battle.level.battle_music_path] as AudioStream
	for actor: EnemyData in _actors:
		battle.actors[actor.id] = EnemyData.Prepared.new(actor, resources)
	for skill: SkillData in _skills:
		battle.skills[skill.id] = SkillData.Prepared.new(skill, _pets.get(skill), resources)
	for item: ItemData.Prepared in battle.items.values():
		item.texture = resources.get(item.data.texture_path) as Texture2D
		item.particle_texture = resources.get(item.data.particle_texture_path) as Texture2D
	battle.reward_icon = resources.get(_reward_path) as Texture2D

# --- Private ---

func _add(path: String) -> void:
	if not path.is_empty() and not _seen.has(path):
		_seen[path] = true
		paths.append(path)


func _actor(actor: EnemyData) -> void:
	if _actors.has(actor):
		return
	_actors.append(actor)
	for path: String in [actor.rig_scene_path, actor.texture_path, actor.defeated_texture_path,
			actor.aura_path, actor.arrival_particle_path]:
		_add(path)
	for skill: SkillData in actor.skills:
		_skill(skill)


func _skill(skill: SkillData) -> void:
	if _skills.has(skill):
		return
	_skills.append(skill)
	for path: String in [skill.icon_texture_path, skill.cast_scene_path, skill.cast_texture_path,
			skill.hit_scene_path, skill.hit_texture_path, skill.after_hit_scene_path, skill.after_hit_texture_path]:
		_add(path)
	if skill.enemy_summon != null:
		for variant: EnemyData in skill.enemy_summon.variants:
			_actor(variant)
	var pet: PetData = skill.pet
	if pet != null:
		_pets[skill] = pet
		_actor(pet.actor)
		for form: EnemyData in pet.upgrades:
			_actor(form)
