class_name BattleReward extends RefCounted

# --- State ---

var rating: Constants.LevelState = Constants.LevelState.UNLOCKED
var money: int = 0
var base_money: int = 0
var combo_multiplier: float = 1.0
var accuracy_multiplier: float = 1.0
var claimed: bool = false
var enemy_money: int = 0
