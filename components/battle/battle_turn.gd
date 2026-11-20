class_name BattleTurn extends RefCounted

# --- State ---

# A disposable result, not content/configuration. No Resource is mutated.
var battle_id: int
var turn_id: int
var action_id: int
var is_skill_action: bool = false
var selected_slot: int = -1
var correct_slot: int
var target_slot: int
var counter_slot: int = -1
var counter_skill: SkillData
var hit_skill: SkillData
var hit_damage: int
var defense: int = 0
var is_correct: bool
var prompt: String
var expected_answer: String
var selected_answer: String
var player_health: int
var enemy_health: Array[int] = []
var base_enemy_health: Array[int] = []
var skills: Array[SkillActivation] = []
var combo: int = 0
var shield: int = 0
var absorbed_damage: int = 0
var player_damage: int = 0
var base_player_health: int = 0
var charges: Array[int] = []
var counter_frozen: bool = false
var freeze_charges: int = 0
var reflect_charges: int = 0
var hint_charges: int = 0
var reflected_damage: int = 0
var defeated_slots: Array[int] = []
var action_enemy_health: Array[int] = []
var after_burn_health: Array[int] = []
var burn_damage: Array[int] = []
var poison_damage: Array[int] = []
var enemy_burn_turns: Array[int] = []
var enemy_poison_turns: Array[int] = []
var action_burn_turns: Array[int] = []
var action_poison_turns: Array[int] = []
var after_burn_turns: Array[int] = []
var counter_player_health: int = 0
var after_player_burn_health: int = 0
var player_burn_damage: int = 0
var player_poison_damage: int = 0
var player_burn_turns: int = 0
var player_poison_turns: int = 0
var player_weakness_turns: int = 0
var applied_player_effects: Array[int] = []
var enemy_healing: int = 0
var pet_target_slot: int = -1
var pet_damage: int = 0
var pet_enemy_health: Array[int] = []
var counter_targets_pet: bool = false
var pet_damage_taken: int = 0
var counter_pet_health: int = 0
var pet_burn_damage: int = 0
var after_pet_burn_health: int = 0
var pet_poison_damage: int = 0
var pet_health: int = 0
var base_statuses: BattleStatusSnapshot
var action_statuses: BattleStatusSnapshot
var after_burn_statuses: BattleStatusSnapshot
var after_enemy_statuses: BattleStatusSnapshot
var after_player_burn_statuses: BattleStatusSnapshot
var after_pet_burn_statuses: BattleStatusSnapshot
var final_statuses: BattleStatusSnapshot
