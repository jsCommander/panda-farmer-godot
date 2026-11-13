class_name BattleData extends BaseGameData

@export var title: String
@export var subtitle: String
@export var deck: LearningDeck
@export var player: CombatantData
@export var enemies: Array[CombatantData] = []
@export_range(1, 100) var hit_damage: int = 1
@export_range(1, 100) var mistake_damage: int = 1
@export_range(0.01, 2.0) var approach_duration: float = 0.28
@export_range(0.01, 2.0) var impact_duration: float = 0.24
@export_range(0.01, 2.0) var return_duration: float = 0.22
@export_range(0.01, 3.0) var feedback_duration: float = 0.9
@export var feedback: BattleFeedback


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if enemies.is_empty() or enemies.size() > 3:
		errors.append("Prototype supports 1–3 enemies.")
	if player == null or player.max_health < 1 or player.rig_scene == null:
		errors.append("Player needs a rig and positive HP.")
	for enemy: CombatantData in enemies:
		if enemy == null or enemy.max_health < 1 or enemy.rig_scene == null:
			errors.append("Enemy needs a rig and positive HP.")
	if hit_damage < 1 or mistake_damage < 1:
		errors.append("Damage must be positive.")
	if minf(approach_duration, minf(impact_duration, minf(return_duration, feedback_duration))) <= 0.0:
		errors.append("Animation durations must be positive.")
	if feedback == null:
		errors.append("Battle feedback is missing.")
	if deck == null:
		errors.append("Learning deck is missing.")
	else:
		errors.append_array(deck.validate(maxi(2, enemies.size())))
	return errors
