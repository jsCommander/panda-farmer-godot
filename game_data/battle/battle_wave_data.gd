class_name BattleWaveData extends Resource

# --- Exports ---

@export var enemies: Array[EnemyData] = []
@export var boss_line: String
@export var panda_reply: String

# --- Public ---

func capacity() -> int:
	return enemies.size()


func boss() -> EnemyData:
	for enemy: EnemyData in enemies:
		if enemy.role == Constants.EnemyRole.BOSS:
			return enemy
	return null
