class_name ForestTrialScreen extends Control

# --- Constants ---

const CLEARING: Texture2D = preload("res://assets/battle/backgrounds/forest_clearing.png")
const PAUSE: PackedScene = preload("res://components/ui/dialog_pause/ui_dialog_pause.tscn")
const PANDA_FIGHTER: PackedScene = preload("res://components/fighter/battle_fighter.tscn")
const SKILL_ART: Array[SkillData] = [
	preload("res://game_data/skill/basic_attack.tres"),
	preload("res://game_data/skill/forest/forest_balm.tres"),
	preload("res://game_data/skill/space/star_lance.tres"),
]
const SKILL_DISPLAY_ORDER: Array[int] = [ForestTrial.Skill.STRIKE, ForestTrial.Skill.ULTIMATE, ForestTrial.Skill.HEAL]
const NARRATION_DELAY: float = 0.28
const FIELD_SIZE: Vector2 = Vector2(1920, 1080)
const CAST_WINDUP: float = 0.38

# --- Signals ---

signal returned(victory: bool)

# --- @onready ---

@onready var battle_ui: BattleUI = %TrialBattleUI
@onready var charge_pips: ChargePips = %TrialCharges
@onready var outcome: HBoxContainer = %TrialOutcome
@onready var return_button: Button = %TrialReturn
@onready var retry_button: Button = %TrialRetry

# --- State ---

var _allies: Array[ForestTrialActor] = []
var _enemies: Array[ForestTrialActor] = []
var _field: Node2D
var _panda: BattleFighter
var _effects: EffectPool
var _slots: Array[SkillSlotData] = []
var _model: ForestTrial
var _picker: QuestionPicker
var _question: QuestionPicker.Result
var _roster: Array[int]
var _gear: int
var _advanced: bool
var _leader: int
var _round_active: bool = false
var _battle_over: bool = false
var _victory: bool = false
var _battle_id: int = 0

# --- Lifecycle ---

func _ready() -> void:
	var backdrop: TextureRect = TextureRect.new()
	backdrop.texture = CLEARING
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	_field = Node2D.new()
	add_child(_field)
	_panda = PANDA_FIGHTER.instantiate()
	_field.add_child(_panda)
	_panda.set_formation(Vector2(182, 683))
	_panda.configure_player(CharacterData.new())
	_panda.scale = Vector2(0.47, 0.47)
	_panda.health_display.hide()
	_build_team(_allies, [795.0, 548.0])
	_build_team(_enemies, [1120.0, 1395.0, 1670.0])
	_effects = EffectPool.new()
	_field.add_child(_effects)
	_effects.set_presentation_host(_field)
	resized.connect(_fit_field)
	_fit_field()
	for index: int in SKILL_ART.size():
		var slot: SkillSlotData = SkillSlotData.new()
		slot.skill = SKILL_ART[index].duplicate()
		slot.skill.display_name = ForestTrial.SKILL_NAMES[index]
		slot.threshold = ForestTrial.COSTS[index]
		_slots.append(slot)
	battle_ui.panda_status.hide()
	battle_ui.battle_progress.configure(1, false)
	battle_ui.answers.selected.connect(_on_answer_pressed)
	battle_ui.skill_hand.skill_requested.connect(_on_skill_pressed)
	battle_ui.pause_requested.connect(_on_pause_requested)
	retry_button.pressed.connect(_start)
	return_button.pressed.connect(_on_return_pressed)
	battle_ui.hide()
	hide()


# --- Handlers ---

func _on_answer_pressed(index: int) -> void:
	if _round_active or _battle_over:
		return
	_round_active = true
	var current_id: int = _battle_id
	var correct: bool = index == _question.correct_slot
	_model.earn(correct)
	_picker.record_answer(correct)
	battle_ui.answers.show_answer(index, correct)
	if not correct:
		battle_ui.answers.show_answer(_question.correct_slot, true)
	elif _question.question.pronunciation != null:
		SB.answer_pronunciation_requested.emit(_question.question.pronunciation)
	_refresh()
	await get_tree().create_timer(0.75, false).timeout
	for fighter: ForestTrial.Fighter in _model.initiative_order():
		if current_id != _battle_id:
			return
		if fighter.hp <= 0:
			continue
		var action: ForestTrial.Action = _model.act(fighter)
		if action == null:
			break
		var target_actor: ForestTrialActor = _actor(action.target)
		_actor(fighter).cue_action(target_actor.position, action.healing)
		target_actor.cue_impact(action.healing)
		_refresh()
		if _battle_over:
			return
		await get_tree().create_timer(NARRATION_DELAY, false).timeout
	if current_id == _battle_id:
		_round_active = false
		_next_question()
		_refresh()


func _on_skill_pressed(skill: int) -> void:
	if _round_active or _battle_over:
		return
	var targets: Array[ForestTrial.Fighter] = _model.cast(skill)
	if targets.is_empty():
		return
	var current_id: int = _battle_id
	_round_active = true
	charge_pips.display(_model.charges)
	battle_ui.skill_hand.flash(skill)
	battle_ui.answers.set_enabled(false)
	var locked: Array[int] = [_model.charges, _model.charges, _model.charges]
	battle_ui.skill_hand.lock(locked)
	var art: SkillData = SKILL_ART[skill]
	var source: Vector2 = _field.to_global(_panda.effect_position())
	_panda.punch(CAST_WINDUP)
	var sounds: Array[Constants.Sfx] = [Constants.Sfx.SKILL_ATTACK, Constants.Sfx.SKILL_SUPPORT, Constants.Sfx.ULTIMATE]
	AM.play_battle_sfx(sounds[skill])
	for target: ForestTrial.Fighter in targets:
		_show_particles(art.cast_scene, art.cast_texture, source, _actor(target).effect_position(),
			deg_to_rad(art.cast_forward_degrees), CAST_WINDUP)
	await get_tree().create_timer(CAST_WINDUP, false).timeout
	if current_id != _battle_id:
		return
	for target: ForestTrial.Fighter in targets:
		var actor: ForestTrialActor = _actor(target)
		var impact: Vector2 = actor.effect_position()
		var outward: Vector2 = impact + (impact - source)
		_show_particles(art.hit_scene, art.hit_texture, impact, outward)
		_show_particles(art.after_hit_scene, art.after_hit_texture, impact, outward)
		actor.cue_impact(skill == ForestTrial.Skill.HEAL)
	_round_active = false
	_refresh()


func _on_pause_requested() -> void:
	if battle_ui.dialog_manager.is_open:
		return
	var result: Dictionary = await battle_ui.dialog_manager.open_dialog(
		PAUSE, {"in_battle": true, "allow_exit": false}, true)
	if result.get("restart", false):
		_start()
	elif result.get("map", false):
		_on_return_pressed()


func _on_return_pressed() -> void:
	_battle_id += 1
	_effects.clear_all()
	battle_ui.hide()
	hide()
	returned.emit(_victory)


# --- Public ---

func open_trial(roster: Array[int], gear: int, advanced: bool, leader: int) -> void:
	_roster = roster.duplicate()
	_gear = gear
	_advanced = advanced
	_leader = leader
	show()
	battle_ui.show()
	_start()


# --- Private ---

func _start() -> void:
	_battle_id += 1
	_effects.clear_all()
	_model = ForestTrial.new(_roster, _gear, _advanced, _leader)
	var level_id: String = "forest_quiz" if _advanced else "forest_nouns"
	var pool: Dictionary[LearningQuestion, LearningTopic] = PD.campaign.learning_questions(DR.levels[level_id])
	_picker = QuestionPicker.new(pool)
	_round_active = false
	_battle_over = false
	_victory = false
	battle_ui.answers.set_answer_font(PD.campaign.learning_course.answer_font)
	_next_question()
	_refresh()


func _next_question() -> void:
	_question = _picker.get_next_question()
	battle_ui.set_prompt(_question.question.text)
	battle_ui.answers.present(_question.options)


func _refresh() -> void:
	for index: int in range(_allies.size()):
		_allies[index].display(_model.allies[index])
	for index: int in range(_enemies.size()):
		_enemies[index].display(_model.enemies[index])
	_victory = _model.front(_model.enemies) == null
	_battle_over = _victory or _model.front(_model.allies) == null
	charge_pips.display(_model.charges)
	battle_ui.answers.set_enabled(not _round_active and not _battle_over)
	battle_ui.answers.visible = not _battle_over
	var usable: Array[bool] = []
	for rule: SkillSlotData in _slots:
		usable.append(not _round_active and not _battle_over and _model.charges >= rule.threshold)
	usable[ForestTrial.Skill.HEAL] = usable[ForestTrial.Skill.HEAL] and _model.wounded(_model.allies) != null
	battle_ui.skill_hand.configure_shared_charge(_slots, _model.charges, usable, SKILL_DISPLAY_ORDER)
	battle_ui.battle_progress.set_progress(int(_victory))
	outcome.visible = _battle_over
	retry_button.visible = not _victory
	if _battle_over:
		battle_ui.set_prompt("Победа!" if _victory else "Отряд выбыл")


func _build_team(actors: Array[ForestTrialActor], ranks: Array[float]) -> void:
	for x: float in ranks:
		for y: float in [610.0, 805.0]:
			var actor: ForestTrialActor = ForestTrialActor.new()
			actor.position = Vector2(x, y)
			_field.add_child(actor)
			actors.append(actor)


func _fit_field() -> void:
	_field.scale = size / FIELD_SIZE


func _actor(fighter: ForestTrial.Fighter) -> ForestTrialActor:
	return _allies[fighter.slot] if fighter.ally else _enemies[fighter.slot]


func _show_particles(scene: PackedScene, texture: Texture2D, origin: Vector2,
		target: Vector2, artwork_forward: float = 0.0, flight_time: float = 0.0) -> void:
	if scene == null:
		return
	var data: ParticleEffectData = ParticleEffectData.new()
	data.texture = texture
	data.target = target
	data.artwork_forward = artwork_forward
	data.flight_time = flight_time
	data.emission_space = _field.global_transform
	_effects.show(origin, scene, data)
