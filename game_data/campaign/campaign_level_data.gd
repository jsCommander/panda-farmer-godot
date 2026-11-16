class_name CampaignLevelData extends BaseGameData

@export var display_name: String
@export_multiline var description: String
@export var topic_tag: String
@export var map_position: Vector2
@export var encounter: BattleData
@export var deck: LearningDeck
@export var enemy_roster: Array[CombatantData] = []
@export var is_boss: bool = false
@export var boss_texture: Texture2D
@export var boss_target_rig: PackedScene
@export var boss_target_textures: Array[Texture2D] = []
@export var boss_overhead_offset: Vector2 = Vector2(0, -425)


func create_encounter() -> BattleData:
	if encounter == null:
		return null
	# A disposable configuration: shared balance/decks/combatants are never edited.
	var result: BattleData = encounter.duplicate()
	result.id = id
	result.title = display_name
	result.subtitle = topic_tag
	result.deck = deck
	if not enemy_roster.is_empty():
		result.enemies = enemy_roster.duplicate()
	result.waves = preload("res://game_data/battle/default_waves.tres")
	result.boss_texture = boss_texture if is_boss else null
	if is_boss and boss_target_rig != null:
		result.boss_enemies = []
		# Boss parts keep their authored roster when ordinary enemies are expanded.
		var target_count: int = result.enemies.size()
		if not boss_target_textures.is_empty():
			target_count = mini(target_count, boss_target_textures.size())
		for slot: int in target_count:
			var enemy: CombatantData = result.enemies[slot]
			var target: CombatantData = enemy.duplicate()
			target.rig_scene = boss_target_rig
			target.tint = Color.WHITE
			target.texture = boss_target_textures[slot] if slot < boss_target_textures.size() else null
			target.overhead_offset = boss_overhead_offset
			result.boss_enemies.append(target)
	return result
