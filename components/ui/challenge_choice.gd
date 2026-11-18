extends Control

# --- @onready ---

@onready var accept_button: Button = %Accept
@onready var decline_button: Button = %Decline
@onready var attack_value: Label = %AttackValue
@onready var defense_value: Label = %DefenseValue
@onready var stars_value: Label = %StarsValue

# --- Lifecycle ---

func _ready() -> void:
	hide()
	accept_button.pressed.connect(func() -> void: SB.challenge_selected.emit(true))
	decline_button.pressed.connect(func() -> void: SB.challenge_selected.emit(false))
	SB.battle_started.connect(func(_config: BattleData) -> void: hide())
	SB.battle_changed.connect(_on_battle_changed)


# --- Handlers ---

func _on_battle_changed(session: BattleSession) -> void:
	visible = session.state == Constants.BattleState.CHOOSING_CHALLENGE
	if not visible:
		return
	var next: int = session.challenges_taken + 1
	var damage: int = session.config.hit_damage + session.config.waves.damage_bonuses[next]
	var shield_gain: int = mini(session.config.waves.challenge_shield, session.config.max_shield - session.shield)
	attack_value.text = "%d → %d" % [session.hit_damage(), damage]
	defense_value.text = "%d → %d" % [session.shield, session.shield + shield_gain]
	stars_value.text = "%d → %d" % [1 + session.challenges_taken, 1 + next]
