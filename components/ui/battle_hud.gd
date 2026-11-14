extends Control

# Only actionable learning content and a compact player status stay on the battlefield.
@onready var prompt_label: Label = %PromptLabel
@onready var hearts: HBoxContainer = %Hearts
@onready var coins_label: Label = %CoinsLabel
@onready var progress_label: Label = %ProgressLabel
@onready var skill_icons: Array[Label] = [%Skill1Icon, %Skill2Icon, %Skill3Icon]
@onready var skill_counts: Array[Label] = [%Skill1Count, %Skill2Count, %Skill3Count]
@onready var coin_flight: CoinFlight = %CoinFlight
@onready var result_overlay: Control = %ResultOverlay
var _skills: Array[SkillData] = []
var _slots: Array[SkillSlotData] = []


func _ready() -> void:
	SB.battle_started.connect(_on_battle_started)
	SB.question_changed.connect(_on_question_changed)
	SB.battle_changed.connect(_on_battle_changed)
	SB.turn_started.connect(_on_turn_started)
	SB.battle_finished.connect(_on_battle_finished)
	SB.skill_presented.connect(_on_skill_presented)
	SB.profile_changed.connect(_on_profile_changed)
	SB.player_health_presented.connect(_show_health)
	SB.coin_pickup_presented.connect(_on_coin_pickup)
	%ContinueButton.pressed.connect(func() -> void: SB.map_requested.emit())
	coin_flight.arrived.connect(_on_coin_arrived)
	_on_profile_changed()
	result_overlay.hide()


func _on_battle_started(config: BattleData) -> void:
	for child: Node in hearts.get_children():
		hearts.remove_child(child)
		child.queue_free()
	for index: int in config.player.max_health:
		var heart: Label = Label.new()
		heart.text = "♥"
		heart.add_theme_font_size_override("font_size", 58)
		heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hearts.add_child(heart)
	_show_health(config.player.max_health)
	coin_flight.cancel()
	result_overlay.hide()


func _on_question_changed(session: BattleSession) -> void:
	prompt_label.text = session.entry.prompt
	var length: int = session.entry.prompt.length()
	prompt_label.add_theme_font_size_override("font_size", 44 if length > 30 else (60 if length > 16 else 86))


func _on_battle_changed(session: BattleSession) -> void:
	_skills = session.skills
	_slots = session.slot_rules
	_show_health(session.player_health)
	_refresh_skills(session.charges)
	progress_label.text = "%d / %d" % [mini(session.defeated_count, session.config.victory_target()), session.config.victory_target()]
	progress_label.tooltip_text = "Разбей %d целей босса" % session.config.victory_target() if session.config.boss_texture != null else "Победи %d врагов" % session.config.victory_target()


func _on_turn_started(turn: BattleTurn) -> void:
	_refresh_skills(turn.charges)


func _on_skill_presented(activation: SkillActivation) -> void:
	var icon: Label = skill_icons[activation.slot]
	icon.modulate = Color(1.7, 1.7, 1.7)
	create_tween().tween_property(icon, "modulate", Color.WHITE, 0.3)


func _on_battle_finished(session: BattleSession) -> void:
	var won: bool = session.state == Constants.BattleState.VICTORY
	%ResultTitle.text = "Победа!" if won else "Попробуем ещё?"
	%ResultDetail.text = "Ещё один шаг в путешествии!" if won else "Отдохни и попробуй снова."
	var level: CampaignLevelData = DR.level_by_id(session.config.id)
	if won and session.reward.stars == 3 and level != null:
		%ResultDetail.text = "Следующая зона открыта!" if level.is_boss else "Следующая локация открыта!"
		if level == DR.campaign.zones.back().levels.back():
			%ResultDetail.text = "Остров пройден!"
	%ResultStats.text = "%d врагов  ·  %d ошибок  ·  %d%% верных" % [session.defeated_count,
		session.turns - session.correct_answers, LearningUtils.accuracy(session.correct_answers, session.turns)]
	%StarsLabel.text = BattleBalance.stars_text(session.reward.stars)
	%RewardLabel.text = "+%d монет" % (session.reward.coins + session.reward.enemy_coins)
	%RewardLabel.tooltip_text = "За врагов: %d · Бонус за бой: %d" % [session.reward.enemy_coins, session.reward.coins]
	result_overlay.show()
	%ContinueButton.grab_focus()


func _on_profile_changed() -> void:
	coins_label.text = str(PD.profile.coins)


func _on_coin_pickup(origin: Vector2, amount: int) -> void:
	coin_flight.launch(origin, %WalletIcon.get_global_rect().get_center(), amount)


func _on_coin_arrived() -> void:
	coins_label.modulate = Color("e4a42e")
	create_tween().tween_property(coins_label, "modulate", Color.WHITE, 0.2)


func _show_health(current: int) -> void:
	for index: int in hearts.get_child_count():
		(hearts.get_child(index) as Label).add_theme_color_override("font_color",
			Color("d9636d") if index < current else Color("d8dcd1"))
	hearts.tooltip_text = "%d / %d HP" % [current, hearts.get_child_count()]


func _refresh_skills(charges: Array[int]) -> void:
	for index: int in skill_icons.size():
		skill_icons[index].get_parent().visible = index < _skills.size()
		if index >= _slots.size() or index >= _skills.size():
			continue
		var skill: SkillData = _skills[index]
		var rule: SkillSlotData = _slots[index]
		skill_icons[index].text = skill.icon
		skill_icons[index].add_theme_color_override("font_color", skill.color.darkened(0.25))
		skill_counts[index].text = "%d/%d" % [charges[index], rule.threshold]
		skill_icons[index].get_parent().tooltip_text = "%s\n%s\n\nСрабатывает: каждые %d %s." % [
			skill.display_name, skill.description, rule.threshold, rule.trigger_text]
