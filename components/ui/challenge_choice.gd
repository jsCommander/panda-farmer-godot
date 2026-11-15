extends Control


func _ready() -> void:
	hide()
	$Panel/Content/Actions/Accept.pressed.connect(func() -> void: SB.challenge_selected.emit(true))
	$Panel/Content/Actions/Decline.pressed.connect(func() -> void: SB.challenge_selected.emit(false))
	SB.battle_started.connect(func(_config: BattleData) -> void: hide())
	SB.battle_changed.connect(_refresh)


func _refresh(session: BattleSession) -> void:
	visible = session.state == Constants.BattleState.CHOOSING_CHALLENGE
	if not visible:
		return
	var next: int = session.challenges_taken + 1
	var damage: int = session.config.hit_damage + session.config.waves.damage_bonuses[next]
	var shield_gain: int = mini(session.config.waves.challenge_shield, session.config.max_shield - session.shield)
	$Panel/Content/Changes/Attack/Value.text = "%d → %d" % [session.hit_damage(), damage]
	$Panel/Content/Changes/Defense/Value.text = "%d → %d" % [session.shield, session.shield + shield_gain]
	$Panel/Content/Changes/Stars/Value.text = "%d → %d" % [1 + session.challenges_taken, 1 + next]
