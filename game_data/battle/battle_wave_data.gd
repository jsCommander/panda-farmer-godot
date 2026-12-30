class_name BattleWaveData extends Resource

# --- Exports ---

@export var enemies: Array[EnemyData] = []
@export var health_bonus: int = 0
@export var strength_bonus: int = 0
@export var boss_line: String
@export var panda_reply: String

# --- Public ---

func combatants() -> Array[EnemyData]:
	if health_bonus == 0 and strength_bonus == 0:
		return enemies
	var squad: Array[EnemyData] = []
	for enemy: EnemyData in enemies:
		var fighter: EnemyData = enemy.duplicate()
		fighter.max_health += health_bonus
		fighter.strength += strength_bonus
		squad.append(fighter)
	return squad


func capacity() -> int:
	return enemies.size()


func boss() -> EnemyData:
	for enemy: EnemyData in enemies:
		if enemy.role == Constants.EnemyRole.BOSS:
			return enemy
	return null
