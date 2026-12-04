class_name BattleWaveData extends Resource

# --- Exports ---

@export var enemies: Array[EnemyData] = []

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if enemies.is_empty() or enemies.size() > Constants.MAX_ENEMIES:
		errors.append("A wave requires 1–6 enemies.")
	var bosses: int = 0
	var support_ids: PackedStringArray = []
	var companions: int = 0
	for enemy: EnemyData in enemies:
		if enemy == null:
			errors.append("Wave contains a missing enemy.")
			continue
		if enemy.role == Constants.EnemyRole.BOSS:
			bosses += 1
		if enemy.role == Constants.EnemyRole.SUPPORT:
			support_ids.append(enemy.id)
		else:
			companions += 1
	if bosses > 1:
		errors.append("A wave can contain only one boss form.")
	if bosses > 0 and enemies.size() > Constants.MAX_BOSS_ENEMIES:
		errors.append("A boss formation has five positions: one boss and up to four guards.")
	if not support_ids.is_empty() and companions < 2:
		errors.append("Wave %s: support %s requires at least two non-support allies; found %d." % [
			resource_path, ", ".join(support_ids), companions])
	return errors


func capacity() -> int:
	return enemies.size()


func boss() -> EnemyData:
	for enemy: EnemyData in enemies:
		if enemy.role == Constants.EnemyRole.BOSS:
			return enemy
	return null
