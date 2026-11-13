class_name BattleSession extends RefCounted

# --- State ---

var config: BattleData
var battle_id: int
var state: Constants.BattleState = Constants.BattleState.AWAITING_ANSWER
var player_health: int
var enemy_health: Array[int] = []
var entry: LearningEntry
var options: Array[LearningEntry] = []
var turns: int = 0
var correct_answers: int = 0
var _sampler: QuestionSampler
var _last_correct: bool = false

# --- Public ---

func start(data: BattleData, run_id: int, random_seed: int = -1) -> void:
	config = data
	battle_id = run_id
	state = Constants.BattleState.AWAITING_ANSWER
	player_health = config.player.max_health
	enemy_health.clear()
	for enemy: CombatantData in config.enemies:
		enemy_health.append(enemy.max_health)
	turns = 0
	correct_answers = 0
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	if random_seed < 0:
		rng.randomize()
	else:
		rng.seed = random_seed
	_sampler = QuestionSampler.new(config.deck, rng)
	entry = _sampler.next_entry()
	options = _sampler.options_for(entry, enemy_health)


func answer(slot: int) -> BattleTurn:
	if state != Constants.BattleState.AWAITING_ANSWER:
		return null
	if slot < 0 or slot >= enemy_health.size() or enemy_health[slot] <= 0:
		return null
	state = Constants.BattleState.RESOLVING
	turns += 1
	_last_correct = options[slot] == entry
	if _last_correct:
		correct_answers += 1
		enemy_health[slot] = maxi(0, enemy_health[slot] - config.hit_damage)
	else:
		player_health = maxi(0, player_health - config.mistake_damage)
	var result: BattleTurn = BattleTurn.new()
	result.battle_id = battle_id
	result.turn_id = turns
	result.selected_slot = slot
	result.correct_slot = options.find(entry)
	result.is_correct = _last_correct
	result.prompt = entry.prompt
	result.expected_answer = entry.answer
	result.selected_answer = options[slot].answer
	result.player_health = player_health
	result.enemy_health = enemy_health.duplicate()
	return result


func finish_turn() -> void:
	if state != Constants.BattleState.RESOLVING:
		return
	if player_health <= 0:
		state = Constants.BattleState.DEFEAT
	elif alive_count() == 0:
		state = Constants.BattleState.VICTORY
	else:
		state = Constants.BattleState.AWAITING_ANSWER
		if _last_correct:
			entry = _sampler.next_entry()
		options = _sampler.options_for(entry, enemy_health)


func alive_count() -> int:
	var count: int = 0
	for health: int in enemy_health:
		if health > 0:
			count += 1
	return count


func is_finished() -> bool:
	return state in [Constants.BattleState.VICTORY, Constants.BattleState.DEFEAT]
