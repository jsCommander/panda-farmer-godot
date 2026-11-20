class_name BattleWaveData extends Resource

# --- Exports ---

@export var enemies: Array[EnemyData] = []

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if enemies.is_empty() or enemies.size() > Constants.MAX_ENEMIES:
		errors.append("A wave requires 1–6 enemies.")
	for enemy: EnemyData in enemies:
		_validate_enemy(enemy, [], errors)
	if capacity() > Constants.MAX_ENEMIES:
		errors.append("Wave forms and summons exceed the scene capacity.")
	return errors


func capacity() -> int:
	var total: int = 0
	for enemy: EnemyData in enemies:
		total += _capacity(enemy, [])
	return total

# --- Private ---

func _validate_enemy(enemy: EnemyData, ancestors: Array[EnemyData], errors: PackedStringArray) -> void:
	if enemy == null:
		errors.append("Wave contains a missing enemy.")
		return
	if ancestors.has(enemy):
		errors.append("Enemy forms and summons contain a cycle: " + enemy.id)
		return
	errors.append_array(enemy.validate())
	var path: Array[EnemyData] = ancestors.duplicate()
	path.append(enemy)
	for phase: EnemyData in enemy.phases:
		if phase != null and not phase.phases.is_empty():
			errors.append("A following form cannot define another form sequence: " + phase.id)
	for child: EnemyData in enemy.phases + enemy.summons:
		_validate_enemy(child, path, errors)


func _capacity(enemy: EnemyData, ancestors: Array[EnemyData]) -> int:
	if enemy == null or ancestors.has(enemy):
		return 0
	var path: Array[EnemyData] = ancestors.duplicate()
	path.append(enemy)
	var helpers: int = 0
	for summon: EnemyData in enemy.summons:
		helpers += _capacity(summon, path)
	var total: int = 1 + helpers
	for phase: EnemyData in enemy.phases:
		var phase_helpers: int = 0
		if phase != null:
			for summon: EnemyData in phase.summons:
				phase_helpers += _capacity(summon, path)
		total = maxi(total, 1 + phase_helpers)
	return total
