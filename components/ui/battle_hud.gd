extends Control

const STAR_TEXTURE: Texture2D = preload("res://assets/battle/icons/rough/star.png")

# Only actionable learning content and a compact player status stay on the battlefield.
@onready var prompt_label: Label = %PromptLabel
@onready var player_health: HealthDisplay = %PlayerHealth
@onready var coins_label: Label = %CoinsLabel
@onready var stars_label: Label = %StarsLabel
@onready var battle_progress: BattleProgress = %BattleProgress
@onready var skill_icons: Array[TextureRect] = [%Skill1Icon, %Skill2Icon, %Skill3Icon]
@onready var skill_counts: Array[Label] = [%Skill1Count, %Skill2Count, %Skill3Count]
@onready var coin_flight: CoinFlight = %CoinFlight
@onready var result_overlay: Control = %ResultOverlay
@onready var result_stars: HBoxContainer = %ResultStars
var _skills: Array[SkillData] = []
var _slots: Array[SkillSlotData] = []
var _zone_access: Array[bool] = []
var _player_max_health: int = 0


func _ready() -> void:
	SB.battle_started.connect(_on_battle_started)
	SB.question_changed.connect(_on_question_changed)
	SB.battle_changed.connect(_on_battle_changed)
	SB.turn_started.connect(_on_turn_started)
	SB.battle_finished.connect(_on_battle_finished)
	SB.skill_presented.connect(_on_skill_presented)
	SB.profile_changed.connect(_on_profile_changed)
	SB.player_health_presented.connect(_show_health)
	SB.player_stats_presented.connect(func(armor: int) -> void:
		%DefenseStat.text = str(armor))
	SB.coin_pickup_presented.connect(_on_coin_pickup)
	%ContinueButton.pressed.connect(func() -> void: SB.map_requested.emit())
	coin_flight.arrived.connect(_on_coin_arrived)
	_on_profile_changed()
	for index: int in 3:
		result_stars.add_child(_make_icon(STAR_TEXTURE, Vector2(64, 64)))
	result_overlay.hide()


func _on_battle_started(config: BattleData) -> void:
	battle_progress.configure(config.victory_target(), config.boss_texture != null, config.waves != null,
		config.waves.choices_after if config.waves != null else PackedInt32Array())
	_zone_access.clear()
	for index: int in DR.campaign.zones.size():
		_zone_access.append(PD.profile.is_zone_unlocked(index, DR.campaign))
	_player_max_health = config.player.max_health
	_show_health(_player_max_health)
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
	battle_progress.set_progress(session.packs_completed if session.config.waves != null else session.defeated_count,
		session.choices_made, session.state == Constants.BattleState.CHOOSING_CHALLENGE)
	%AttackStat.text = str(session.hit_damage())
	%DefenseStat.text = str(session.armor)
	%PoisonStatus.visible = session.player_poison_turns > 0
	%BurnStatus.visible = session.player_burn_turns > 0
	%WeakStatus.visible = session.player_weakness_turns > 0
	%PoisonCount.text = str(session.player_poison_turns)
	%BurnCount.text = str(session.player_burn_turns)
	%WeakCount.text = str(session.player_weakness_turns)
	%PlayerAilments.visible = session.player_poison_turns + session.player_burn_turns + session.player_weakness_turns > 0


func _on_turn_started(turn: BattleTurn) -> void:
	_refresh_skills(turn.charges)


func _on_skill_presented(activation: SkillActivation) -> void:
	var icon: TextureRect = skill_icons[activation.slot]
	icon.modulate = Color(1.7, 1.7, 1.7)
	create_tween().tween_property(icon, "modulate", Color.WHITE, 0.3)


func _on_battle_finished(session: BattleSession) -> void:
	var won: bool = session.state == Constants.BattleState.VICTORY
	%ResultTitle.text = "Победа!" if won else "Попробуем ещё?"
	%ResultDetail.text = "Ещё один шаг в путешествии!" if won else "Отдохни и попробуй снова."
	var level: CampaignLevelData = DR.level_by_id(session.config.id)
	if won and level != null:
		var zone: ZoneData = DR.zone_for_level(level.id)
		var zone_index: int = DR.campaign.zones.find(zone)
		# Reward persistence is a separate listener; this works before or after it.
		var projected: CampaignProfile = CampaignProfile.new()
		projected.stars.assign(PD.profile.stars)
		projected.stars[level.id] = maxi(session.reward.stars, projected.stars.get(level.id, 0))
		if not level.is_boss:
			var next: CampaignLevelData = zone.levels[zone.levels.find(level) + 1]
			if projected.is_level_unlocked(next.id, DR.campaign):
				%ResultDetail.text = "Следующая локация открыта!"
			elif projected.incomplete_zone_before(zone_index, DR.campaign) != null:
				%ResultDetail.text = "Уровень пройден! Сначала заверши предыдущие зоны."
			else:
				%ResultDetail.text = "Уровень пройден! Для продолжения зоны нужно ещё %d ★." % (zone.required_stars - projected.total_stars())
		elif projected.incomplete_zone_before(zone_index + 1, DR.campaign) != null:
			%ResultDetail.text = "Уровень пройден! Заверши все предыдущие уровни хотя бы на 1 ★."
		elif zone_index == DR.campaign.zones.size() - 1:
			%ResultDetail.text = "Остров пройден!"
		else:
			var needed: int = DR.campaign.zones[zone_index + 1].required_stars
			%ResultDetail.text = "Следующая зона открыта!" if projected.is_zone_unlocked(zone_index + 1, DR.campaign) else "Зона пройдена! До следующей зоны осталось %d ★." % (needed - projected.total_stars())
		for index: int in range(1, _zone_access.size()):
			var next_zone: ZoneData = DR.campaign.zones[index]
			if not _zone_access[index] and projected.is_zone_unlocked(index, DR.campaign):
				%ResultDetail.text = "Открыта зона «%s»!" % next_zone.display_name
	%ResultStats.text = "%d врагов  ·  %d ошибок  ·  %d%% верных" % [session.defeated_count,
		session.turns - session.correct_answers, LearningUtils.accuracy(session.correct_answers, session.turns)]
	for index: int in result_stars.get_child_count():
		(result_stars.get_child(index) as TextureRect).modulate = Color.WHITE if index < session.reward.stars else Color(1, 1, 1, 0.2)
	result_stars.tooltip_text = "%d / 3" % session.reward.stars
	%RewardLabel.text = "+%d" % (session.reward.coins + session.reward.enemy_coins)
	%RewardRow.tooltip_text = "Монеты за врагов: %d · Бонус за бой: %d" % [session.reward.enemy_coins, session.reward.coins]
	result_overlay.show()
	%ContinueButton.grab_focus()


func _on_profile_changed() -> void:
	coins_label.text = str(PD.profile.coins)
	stars_label.text = str(PD.profile.total_stars())


func _on_coin_pickup(origin: Vector2, amount: int) -> void:
	coin_flight.launch(origin, %WalletIcon.get_global_rect().get_center(), amount)


func _on_coin_arrived() -> void:
	coins_label.modulate = Color("e4a42e")
	create_tween().tween_property(coins_label, "modulate", Color.WHITE, 0.2)


func _show_health(current: int) -> void:
	player_health.display(current, _player_max_health)


func _refresh_skills(charges: Array[int]) -> void:
	for index: int in skill_icons.size():
		skill_icons[index].get_parent().visible = index < _skills.size()
		if index >= _slots.size() or index >= _skills.size():
			continue
		var skill: SkillData = _skills[index]
		var rule: SkillSlotData = _slots[index]
		skill_icons[index].texture = skill.icon_texture
		skill_counts[index].text = "%d/%d" % [charges[index], rule.threshold]


func _make_icon(texture: Texture2D, minimum: Vector2) -> TextureRect:
	var image: TextureRect = TextureRect.new()
	image.texture = texture
	image.custom_minimum_size = minimum
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return image
