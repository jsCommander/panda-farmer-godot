class_name BattleTurn extends RefCounted

# A disposable result, not content/configuration. No Resource is mutated.
var battle_id: int
var turn_id: int
var selected_slot: int
var correct_slot: int
var is_correct: bool
var prompt: String
var expected_answer: String
var selected_answer: String
var player_health: int
var enemy_health: Array[int] = []
