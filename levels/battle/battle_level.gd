extends Node2D

# --- Exports ---

@export var battle: BattleData
@export var use_campaign_selection: bool = true
@export var use_profile_skills: bool = true
@export var record_rewards: bool = true
@export var use_profile_equipment: bool = true

# --- @onready ---

@onready var controller: BattleController = %BattleController

# --- Lifecycle ---

func _ready() -> void:
	add_to_group("level")
	SB.map_requested.connect(_on_map_requested)
	SB.battle_finished.connect(_on_battle_finished)
	SB.battle_changed.connect(_on_battle_changed)
	var selected: CampaignLevelData = PD.selected_level() if use_campaign_selection else null
	if selected != null:
		battle = selected.create_encounter()
	if use_profile_equipment and battle != null:
		battle = EquipmentUtils.apply(battle, PD.profile, DR.cosmetics)
	var skills: Array[SkillData] = []
	var slots: Array[SkillSlotData] = []
	if use_profile_skills:
		skills = PD.loadout()
		slots = DR.campaign.skill_slots
	controller.start(battle, skills, slots)

# --- Handlers ---

func _on_map_requested() -> void:
	AM.stop_battle_sfx()
	get_tree().change_scene_to_file.call_deferred(Constants.MAP_SCENE)


func _on_battle_finished(session: BattleSession) -> void:
	if record_rewards:
		PD.complete_battle(session, battle.id)


func _on_battle_changed(session: BattleSession) -> void:
	if record_rewards:
		PD.claim_enemy_coins(session, battle.id)
