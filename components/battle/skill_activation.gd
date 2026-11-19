class_name SkillActivation extends RefCounted

# --- State ---

var skill: SkillData
var slot: int
var combo: int
var enemy_damage: Array[int] = []
var healing: int = 0
var shielding: int = 0
var player_health: int
var shield: int
var enemy_health: Array[int] = []
var freeze_charges: int = 0
var reflect_charges: int = 0
var hint_charges: int = 0
var enemy_burn_turns: Array[int] = []
var enemy_poison_turns: Array[int] = []
var applied_burn: Array[bool] = []
var applied_poison: Array[bool] = []
var pet_state: BattlePetState
var pet_healing: int = 0
var statuses: BattleStatusSnapshot
