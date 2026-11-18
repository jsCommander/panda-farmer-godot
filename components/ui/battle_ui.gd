class_name BattleUI extends LevelUI

# --- Constants ---

const STAR_TEXTURE: Texture2D = preload("res://assets/battle/icons/rough/star.png")

# --- @onready ---

# Only actionable learning content and a compact player status stay on the battlefield.
@onready var panda_status: PandaStatus = %PandaStatus
@onready var coin_flight: CoinFlight = %CoinFlight
@onready var prompt_label: Label = %PromptLabel
@onready var question_panel: PanelContainer = %QuestionPanel
@onready var answers: BattleAnswers = %Answers
@onready var skills_panel: PanelContainer = %SkillsPanel
@onready var battle_progress: BattleProgress = %BattleProgress
@onready var skill_icons: Array[TextureRect] = [%Skill1Icon, %Skill2Icon, %Skill3Icon]
@onready var skill_counts: Array[Label] = [%Skill1Count, %Skill2Count, %Skill3Count]
@onready var skill_views: Array[VBoxContainer] = [%Skill1, %Skill2, %Skill3]
@onready var result_overlay: Control = %ResultOverlay
@onready var result_stars: HBoxContainer = %ResultStars
@onready var continue_button: Button = %ContinueButton
@onready var poison_status: HBoxContainer = %PoisonStatus
@onready var burn_status: HBoxContainer = %BurnStatus
@onready var weak_status: HBoxContainer = %WeakStatus
@onready var poison_count: Label = %PoisonCount
@onready var burn_count: Label = %BurnCount
@onready var weak_count: Label = %WeakCount
@onready var ailments_panel: PanelContainer = %AilmentsPanel
@onready var result_title: Label = %ResultTitle
@onready var result_detail: Label = %ResultDetail
@onready var result_stats: Label = %ResultStats
@onready var reward_label: Label = %RewardLabel
@onready var reward_row: HBoxContainer = %RewardRow
# --- State ---

var panda_data: PandaStatusData = PandaStatusData.new()
var _battle_config: BattleData
var _skills: Array[SkillData] = []
var _slots: Array[SkillSlotData] = []
var _zone_access: Array[bool] = []
var _result_star_icons: Array[TextureRect] = []


# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	panda_status.data = panda_data
	SB.profile_changed.connect(_on_profile_changed)
	SB.battle_started.connect(_on_battle_started)
	SB.question_changed.connect(_on_question_changed)
	SB.battle_changed.connect(_on_battle_changed)
	SB.turn_started.connect(_on_turn_started)
	SB.battle_finished.connect(_on_battle_finished)
	SB.skill_presented.connect(_on_skill_presented)
	SB.player_health_presented.connect(_on_player_health_presented)
	SB.player_stats_presented.connect(_on_player_stats_presented)
	SB.coin_pickup_presented.connect(_on_coin_pickup)
	coin_flight.arrived.connect(_on_coin_arrived)
	continue_button.pressed.connect(func() -> void: SB.map_requested.emit())
	for index: int in 3:
		var star: TextureRect = _make_icon(STAR_TEXTURE, Vector2(64, 64))
		result_stars.add_child(star)
		_result_star_icons.append(star)
	result_overlay.hide()
	_refresh_wallet()


# --- Handlers ---

func _on_profile_changed() -> void:
	# A purchase/reward notification must not overwrite live combat stats.
	_refresh_wallet()


func _on_player_health_presented(current: int) -> void:
	panda_data.health = current


func _on_player_stats_presented(armor: int) -> void:
	_show_player_defense(armor)


func _on_coin_pickup(origin: Vector2, amount: int) -> void:
	coin_flight.launch(origin, panda_status.coin_target(), amount)


func _on_coin_arrived() -> void:
	panda_status.flash_coins()


func _on_battle_started(config: BattleData) -> void:
	_battle_config = config
	panda_data.max_health = config.player.max_health
	panda_data.health = config.player.max_health
	panda_data.attack = config.hit_damage
	_show_player_defense(config.equipment_armor)
	coin_flight.cancel()
	panda_status.reset_coin_flash()
	battle_progress.configure(config.victory_target(), config.boss_texture != null, config.waves != null,
		config.waves.choices_after if config.waves != null else PackedInt32Array())
	_zone_access.clear()
	for index: int in DR.campaign.zones.size():
		_zone_access.append(PD.profile.is_zone_unlocked(index, DR.campaign))
	result_overlay.hide()


func _on_question_changed(session: BattleSession) -> void:
	prompt_label.text = session.entry.prompt
	var length: int = session.entry.prompt.length()
	prompt_label.add_theme_font_size_override("font_size", 44 if length > 30 else (60 if length > 16 else 86))


func _on_battle_changed(session: BattleSession) -> void:
	panda_data.max_health = session.config.player.max_health
	panda_data.health = session.player_health
	panda_data.attack = session.hit_damage()
	_show_player_defense(session.armor)
	_skills = session.skills
	_slots = session.slot_rules
	_refresh_skills(session.charges)
	battle_progress.set_progress(session.packs_completed if session.config.waves != null else session.defeated_count,
		session.choices_made, session.state == Constants.BattleState.CHOOSING_CHALLENGE)
	poison_status.visible = session.player_poison_turns > 0
	burn_status.visible = session.player_burn_turns > 0
	weak_status.visible = session.player_weakness_turns > 0
	poison_count.text = str(session.player_poison_turns)
	burn_count.text = str(session.player_burn_turns)
	weak_count.text = str(session.player_weakness_turns)
	ailments_panel.visible = session.player_poison_turns + session.player_burn_turns + session.player_weakness_turns > 0


func _on_turn_started(turn: BattleTurn) -> void:
	_refresh_skills(turn.charges)


func _on_skill_presented(activation: SkillActivation) -> void:
	var icon: TextureRect = skill_icons[activation.slot]
	icon.modulate = Color(1.7, 1.7, 1.7)
	create_tween().tween_property(icon, "modulate", Color.WHITE, 0.3)


func _on_battle_finished(session: BattleSession) -> void:
	var won: bool = session.state == Constants.BattleState.VICTORY
	result_title.text = "Победа!" if won else "Попробуем ещё?"
	result_detail.text = "Ещё один шаг в путешествии!" if won else "Отдохни и попробуй снова."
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
				result_detail.text = "Следующая локация открыта!"
			elif projected.incomplete_zone_before(zone_index, DR.campaign) != null:
				result_detail.text = "Уровень пройден! Сначала заверши предыдущие зоны."
			else:
				result_detail.text = "Уровень пройден! Для продолжения зоны нужно ещё %d ★." % (zone.required_stars - projected.total_stars())
		elif projected.incomplete_zone_before(zone_index + 1, DR.campaign) != null:
			result_detail.text = "Уровень пройден! Заверши все предыдущие уровни хотя бы на 1 ★."
		elif zone_index == DR.campaign.zones.size() - 1:
			result_detail.text = "Остров пройден!"
		else:
			var needed: int = DR.campaign.zones[zone_index + 1].required_stars
			result_detail.text = "Следующая зона открыта!" if projected.is_zone_unlocked(zone_index + 1, DR.campaign) else "Зона пройдена! До следующей зоны осталось %d ★." % (needed - projected.total_stars())
		for index: int in range(1, _zone_access.size()):
			var next_zone: ZoneData = DR.campaign.zones[index]
			if not _zone_access[index] and projected.is_zone_unlocked(index, DR.campaign):
				result_detail.text = "Открыта зона «%s»!" % next_zone.display_name
	result_stats.text = "%d врагов  ·  %d ошибок  ·  %d%% верных" % [session.defeated_count,
		session.turns - session.correct_answers, LearningUtils.accuracy(session.correct_answers, session.turns)]
	for index: int in _result_star_icons.size():
		_result_star_icons[index].modulate = Color.WHITE if index < session.reward.stars else Color(1, 1, 1, 0.2)
	result_stars.tooltip_text = "%d / 3" % session.reward.stars
	reward_label.text = "+%d" % (session.reward.coins + session.reward.enemy_coins)
	reward_row.tooltip_text = "Монеты за врагов: %d · Бонус за бой: %d" % [session.reward.enemy_coins, session.reward.coins]
	result_overlay.show()
	continue_button.grab_focus()


# --- Private ---

func _refresh_wallet() -> void:
	panda_data.coins = PD.profile.coins
	panda_data.stars = PD.profile.total_stars()


func _show_player_defense(armor: int) -> void:
	if _battle_config != null:
		panda_data.defense = _battle_config.player.defense + armor


func _refresh_skills(charges: Array[int]) -> void:
	for index: int in skill_icons.size():
		skill_views[index].visible = index < _skills.size()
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
