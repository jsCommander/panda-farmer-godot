class_name CampaignLevelData extends BaseGameData

# --- Exports ---

@export var display_name: String
@export_multiline var description: String
@export var topic_tag: String
@export var encounter: BattleData
@export var deck: LearningDeck
@export var enemy_roster: Array[CombatantData] = []
@export var is_boss: bool = false
@export var boss_texture: Texture2D
@export var boss_target_rig: PackedScene
@export var boss_target_textures: Array[Texture2D] = []
@export var boss_overhead_offset: Vector2 = Vector2(0, -425)
@export var boss_combatant: CombatantData
@export var boss_phases: Array[BossPhaseData] = []
@export var rewards: Array[ContentRewardData] = []


# --- Public ---

func create_encounter() -> BattleData:
	if encounter == null:
		return null
	# A disposable configuration: shared balance/decks/combatants are never edited.
	var result: BattleData = encounter.duplicate()
	result.id = id
	result.title = display_name
	result.subtitle = topic_tag
	result.deck = deck
	var roster: Array[CombatantData] = enemy_roster if not enemy_roster.is_empty() else encounter.enemies
	result.enemies = []
	for enemy: CombatantData in roster:
		result.enemies.append(enemy.duplicate())
	result.waves = preload("res://game_data/battle/default_waves.tres")
	result.boss_texture = boss_texture if is_boss else null
	if is_boss and not boss_phases.is_empty():
		result.boss_phases = boss_phases.duplicate()
		result.waves = null
		result.replenish_enemies = false
		result.pack_healing = 0
		return result
	if is_boss and boss_target_rig != null and boss_combatant != null:
		result.boss_enemies = []
		# Boss parts keep their authored roster when ordinary enemies are expanded.
		var target_count: int = result.enemies.size()
		if not boss_target_textures.is_empty():
			target_count = mini(target_count, boss_target_textures.size())
		for slot: int in target_count:
			# Parts share one boss identity/stats; textures remain individually authored.
			var target: CombatantData = boss_combatant.duplicate()
			target.rig_scene = boss_target_rig
			target.tint = Color.WHITE
			target.texture = boss_target_textures[slot] if slot < boss_target_textures.size() else null
			target.overhead_offset = boss_overhead_offset
			result.boss_enemies.append(target)
	return result


func boss_entry() -> CombatantData:
	return boss_combatant
