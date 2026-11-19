class_name BattleData extends BaseGameData

# --- Exports ---

@export var title: String
@export var subtitle: String
@export var background_texture: Texture2D
@export var deck: LearningDeck
@export var player: CombatantData = BattlePlayerAdapter.create(preload("res://game_data/player/player.tres"))
@export var enemies: Array[CombatantData] = []
@export_range(1, 100) var mistake_damage: int = 1
@export_range(0.01, 2.0) var approach_duration: float = 0.22
@export_range(0.01, 2.0) var impact_duration: float = 0.12
@export_range(0.01, 2.0) var return_duration: float = 0.20
@export_range(0.01, 3.0) var feedback_duration: float = 0.10
@export var feedback: BattleFeedback
@export_range(0, 10000) var base_coins: int = 0
@export_range(1, 100) var max_shield: int = 5
@export_range(0.01, 3.0) var skill_duration: float = 0.55
@export_range(0.01, 3.0) var ultimate_duration: float = 0.85
@export_range(0.01, 2.0) var impact_effect_duration: float = 0.40
@export_range(0.0, 20.0) var shake_strength: float = 4.0
@export_range(0, 100) var defeat_target: int = 0
@export var replenish_enemies: bool = true
@export_range(0, 100) var coins_per_enemy: int = 3
@export var boss_texture: Texture2D
@export_range(0.05, 1.0) var status_tick_duration: float = 0.30
@export var waves: BattleWaves
@export var boss_enemies: Array[CombatantData] = []
@export var boss_phases: Array[BossPhaseData] = []
## Постоянное снижение обычного урона от экипировки, отдельно от щитов навыков.
@export_range(0, 20) var equipment_armor: int = 0
@export_range(0, 5) var pack_healing: int = 0

# --- State ---

## Derived from player stats, never an independent encounter balance value.
var hit_damage: int:
	get:
		return player.attack if player != null else 0
	set(value):
		if player != null:
			player = player.duplicate()
			player.attack = value


# --- Public ---

func is_boss() -> bool:
	return not boss_phases.is_empty() or not boss_enemies.is_empty() or boss_texture != null


func boss_entry() -> CombatantData:
	if not boss_phases.is_empty():
		return boss_phases[0].boss
	return boss_enemies[0] if not boss_enemies.is_empty() else null


func victory_target() -> int:
	if not boss_phases.is_empty():
		return boss_phases.size()
	if waves != null:
		return waves.sizes.size()
	return defeat_target if defeat_target > 0 else enemies.size()


func enemy_goal() -> int:
	if not boss_phases.is_empty():
		var total: int = 0
		for phase: BossPhaseData in boss_phases:
			total += phase.helpers.size() + 1
		return total
	if waves == null:
		return victory_target()
	var count: int = 0
	for size: int in waves.sizes:
		count += size
	return count


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if enemies.is_empty() or enemies.size() > 6:
		errors.append("Battle needs 1–6 enemy templates.")
	if defeat_target < 0 or coins_per_enemy < 0 or (boss_phases.is_empty() and waves == null and not replenish_enemies and victory_target() > enemies.size()):
		errors.append("Invalid enemy goal or bounty.")
	if player == null or player.max_health < 1 or player.rig_scene == null:
		errors.append("Player needs a rig and positive HP.")
	else:
		errors.append_array(player.validate())
	for enemy: CombatantData in enemies + boss_enemies:
		if enemy == null or enemy.max_health < 1 or enemy.rig_scene == null:
			errors.append("Enemy needs a rig and positive HP.")
		else:
			errors.append_array(enemy.validate())
	if not boss_phases.is_empty():
		if boss_phases.size() != 3 or waves != null or replenish_enemies:
			errors.append("A phased boss needs exactly three phases, without ordinary waves or replenishment.")
		for phase: BossPhaseData in boss_phases:
			if phase == null:
				errors.append("Boss phase is missing.")
			else:
				errors.append_array(phase.validate())
	if hit_damage < 1 or mistake_damage < 1:
		errors.append("Damage must be positive.")
	if equipment_armor < 0 or pack_healing < 0:
		errors.append("Equipment defense and pack healing must be nonnegative.")
	if max_shield < 1 or minf(skill_duration, minf(ultimate_duration, impact_effect_duration)) <= 0.0 or base_coins < 0 or shake_strength < 0:
		errors.append("Invalid skill or reward configuration.")
	if minf(approach_duration, minf(impact_duration, minf(return_duration, feedback_duration))) <= 0.0:
		errors.append("Animation durations must be positive.")
	if status_tick_duration <= 0.0:
		errors.append("Status tick duration must be positive.")
	if feedback == null:
		errors.append("Battle feedback is missing.")
	if deck == null:
		errors.append("Learning deck is missing.")
	else:
		errors.append_array(deck.validate(3))
	if waves != null:
		errors.append_array(waves.validate())
		if deck != null:
			for index: int in range(1, 3):
				errors.append_array(deck.difficulty(index).validate(3))
	return errors
