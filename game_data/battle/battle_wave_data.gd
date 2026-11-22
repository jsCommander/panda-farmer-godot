class_name BattleWaveData extends Resource

# --- Exports ---

@export var enemies: Array[EnemyData] = []

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if enemies.is_empty() or enemies.size() > Constants.MAX_ENEMIES:
		errors.append("A wave requires 1–6 enemies.")
	var bosses: int = 0
	for enemy: EnemyData in enemies:
		if enemy == null:
			errors.append("Wave contains a missing enemy.")
		elif enemy.role == Constants.EnemyRole.BOSS:
			bosses += 1
	if bosses > 1:
		errors.append("A wave can contain only one boss form.")
	return errors


func capacity() -> int:
	return enemies.size()


func boss() -> EnemyData:
	for enemy: EnemyData in enemies:
		if enemy.role == Constants.EnemyRole.BOSS:
			return enemy
	return null
