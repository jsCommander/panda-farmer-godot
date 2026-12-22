class_name BattleVisuals extends RefCounted

# --- Public ---

static func equipped_skills(slots: Array[SkillSlotData]) -> Array[SkillData]:
	var skills: Array[SkillData] = []
	for slot: SkillSlotData in slots:
		if slot.skill != null:
			skills.append(slot.skill)
	return skills


static func paths_for(waves: Array[BattleWaveData], skills: Array[SkillData]) -> Array[String]:
	var groups: PathGroups = grouped_paths_for(waves, skills)
	groups.enemies.append_array(groups.player_skills)
	return groups.enemies


static func grouped_paths_for(waves: Array[BattleWaveData], skills: Array[SkillData]) -> PathGroups:
	var groups: PathGroups = PathGroups.new()
	var paths: Dictionary[String, bool] = {}
	var visited: Dictionary[Resource, bool] = {}
	for wave: BattleWaveData in waves:
		for enemy: EnemyData in wave.enemies:
			_collect_actor(enemy, paths, visited)
	paths.erase("")
	groups.enemies.assign(paths.keys())
	paths.clear()
	for skill: SkillData in skills:
		_collect_skill(skill, paths, visited)
	paths.erase("")
	for path: String in groups.enemies:
		paths.erase(path)
	groups.player_skills.assign(paths.keys())
	return groups


static func load_all(paths: Array[String]) -> Array[Resource]:
	var visuals: Array[Resource] = []
	var loaded: bool = load_into(paths, visuals)
	assert(loaded, "Could not load the artwork for this battle.")
	return visuals


static func load_into(paths: Array[String], visuals: Array[Resource]) -> bool:
	for path: String in paths:
		if not ResourceLoader.exists(path):
			return false
		var visual: Resource = load(path)
		if visual == null:
			return false
		visuals.append(visual)
	return true

# --- Private ---

static func _collect_actor(actor: EnemyData, paths: Dictionary[String, bool],
		visited: Dictionary[Resource, bool]) -> void:
	if visited.has(actor):
		return
	visited[actor] = true
	for path: String in [actor.rig_scene_path, actor.texture_path, actor.defeated_texture_path,
			actor.aura_path, actor.arrival_particle_path]:
		paths[path] = true
	for skill: SkillData in actor.skills:
		_collect_skill(skill, paths, visited)


static func _collect_skill(skill: SkillData, paths: Dictionary[String, bool],
		visited: Dictionary[Resource, bool]) -> void:
	if visited.has(skill):
		return
	visited[skill] = true
	for path: String in [skill.icon_texture_path, skill.cast_scene_path, skill.cast_texture_path,
			skill.hit_scene_path, skill.hit_texture_path, skill.after_hit_scene_path, skill.after_hit_texture_path]:
		paths[path] = true
	if skill.enemy_summon != null:
		for variant: EnemyData in skill.enemy_summon.variants:
			_collect_actor(variant, paths, visited)
	var pet: PetData = skill.pet
	if pet != null:
		_collect_actor(pet.actor, paths, visited)
		for form: EnemyData in pet.upgrades:
			_collect_actor(form, paths, visited)


class PathGroups extends RefCounted:
	# --- State ---

	var enemies: Array[String] = []
	var player_skills: Array[String] = []
