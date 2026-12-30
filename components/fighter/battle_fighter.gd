class_name BattleFighter extends Node2D

# --- Enums ---

enum SizeKind { ENEMY, PET, BOSS }

# --- Constants ---

const FRAMES: Array[Vector2] = [Vector2(220, 160), Vector2(154, 120), Vector2(760, 480)]
const ART_SCALES: Array[float] = [160.0 / 368.0, 120.0 / 420.0, 1.0]
const AURA_FRAMES: Array[Vector2] = [Vector2(260, 190), Vector2(220, 170), Vector2(600, 520)]
const HEALTH_SCALES: Array[float] = [0.68, 0.6, 0.8]
const SHADOW_WIDTHS: Array[float] = [168.0, 108.0, 432.0]
const ESCAPE_SPEED: float = 1750.0
const STATUS_SCALE: float = 0.68
const OVERHEAD_GAP: float = 12.0
const HEALTH_OFFSET: Vector2 = Vector2(0, 10)
const FLOATING_TEXT_ORIGIN: Vector2 = Vector2(140, -40)
const FLOATING_TEXT_OFFSETS: Array[Vector2] = [Vector2.ZERO, Vector2(34, -30), Vector2(68, 0)]
const DAMAGE_TEXT: PackedScene = preload("res://components/ui/effects/ui_damage_text.tscn")
const STATUS_TEXT: PackedScene = preload("res://components/ui/effects/ui_status_text.tscn")
const SPRITE_EFFECT: PackedScene = preload("res://components/effects/sprite_effect.tscn")
const SHIELD_ICON: Texture2D = preload("res://assets/images/icons/skills/shield.png")

# --- Signals ---

signal escaped
signal returned_home
signal aimed(slot: int)
signal chosen(slot: int)

# --- @onready ---

@onready var visual: HitFlash = %Visual
@onready var aim: Button = %Aim
@onready var health_display: HealthDisplay = %HealthDisplay
@onready var health_anchor: Node2D = %HealthAnchor
@onready var overhead: Node2D = %Overhead
@onready var status_effects: FighterStatus = %StatusEffects
@onready var shadow: Polygon2D = %Shadow
@onready var _ground_shadow_color: Color = shadow.color
@onready var aura: FighterAura = %Aura

# --- State ---

var home_position: Vector2
var _slot: int
var _marked: bool = false
var _maximum_health: int = 1
var _impact_offset: Vector2 = Vector2(0, -120)
var _tint: Color = Color.WHITE
var _effect: Tween
var _destination: Vector2 = Vector2.INF
var _floating_text_count: int = 0
var _is_pet: bool = false
var _health: int = 0
var _spawn: Tween
var _enemy_rig: BaseEnemyRig
var _escape: Tween
var fleeing: bool = false
var _panda: PandaRig
var _frame: Vector2
var _aura_frame: Vector2 = Vector2(300, 400)

# --- Lifecycle ---

func _ready() -> void:
	aim.pressed.connect(_on_chosen)
	aim.mouse_entered.connect(_on_aimed)
	aim.focus_entered.connect(_on_aimed)
	home_position = position

func _draw() -> void:
	if _marked:
		var radius: float = minf(_frame.x * 0.46, 190.0)
		draw_set_transform(Vector2(0, -12), 0, Vector2(1, 0.32))
		draw_circle(Vector2.ZERO, radius, Color("ffdf5438"))
		draw_circle(Vector2.ZERO, radius, Color("412618"), false, 12, true)
		draw_circle(Vector2.ZERO, radius, Color("ffdf54"), false, 7, true)


# --- Handlers ---

func _on_aimed() -> void:
	aimed.emit(_slot)


func _on_chosen() -> void:
	chosen.emit(_slot)


func _on_approach_changed(progress: float) -> void:
	if _destination == Vector2.INF or fleeing:
		return
	position = home_position.lerp(_destination, progress)
	if progress == 0.0:
		returned_home.emit()

# --- Public ---

static func boss_arrival_position(ground: Vector2) -> Vector2:
	return ground + Vector2(0, -FRAMES[SizeKind.BOSS].y * 0.5)


func show_target(marked: bool, selectable: bool, change: int = 0, show_zero: bool = false) -> void:
	aim.visible = selectable
	health_display.show_preview(change, show_zero)
	if _marked != marked:
		_marked = marked
		queue_redraw()


func configure(data: EnemyData, slot: int) -> void:
	_cancel_effects()
	_panda = null
	_is_pet = slot == Constants.BATTLE_PET_SLOT
	_maximum_health = data.max_health
	var size_kind: SizeKind = _size_kind(data, slot)
	_frame = FRAMES[size_kind]
	_slot = slot
	aim.size = Vector2(minf(_frame.x, 330), _frame.y)
	aim.position = -aim.size * Vector2(0.5, 1)
	aim.accessibility_name = data.display_name
	_aura_frame = AURA_FRAMES[size_kind]
	_impact_offset = Vector2(0, -_frame.y * 0.5)
	_tint = data.tint
	scale = Vector2.ONE
	_place_shadow(size_kind)
	health_anchor.position = HEALTH_OFFSET
	health_anchor.scale = Vector2.ONE * HEALTH_SCALES[size_kind]
	status_effects.scale = Vector2.ONE * STATUS_SCALE
	_floating_text_count = 0
	position = home_position
	modulate = Color.WHITE
	visual.position = Vector2.ZERO
	visual.rotation = 0.0
	visual.scale = Vector2.ONE
	visual.modulate = data.tint
	overhead.position = Vector2(0, -_frame.y - OVERHEAD_GAP)
	for child: Node in visual.get_children():
		visual.remove_child(child)
		child.queue_free()
	_enemy_rig = data.rig_scene.instantiate() as BaseEnemyRig
	visual.add_child(_enemy_rig)
	visual.prepare(_enemy_rig)
	_enemy_rig.approach_changed.connect(_on_approach_changed)
	_enemy_rig.configure(data.body_parts, ART_SCALES[size_kind], _is_pet)
	status_effects.clear()
	show_statuses()
	health_display.show()
	show_health(data.max_health)
	set_aura(data.aura)


func configure_player(stats: CharacterData) -> void:
	_cancel_effects()
	_slot = Constants.BATTLE_PLAYER_SLOT
	_frame = Vector2(280, 240)
	aim.size = _frame
	aim.position = Vector2(-_frame.x / 2, -_frame.y)
	aim.accessibility_name = "Панда"
	_is_pet = false
	_aura_frame = Vector2(300, 400)
	_maximum_health = stats.max_health
	_impact_offset = Vector2(0, -120)
	_tint = Color.WHITE
	position = home_position
	modulate = Color.WHITE
	visual.modulate = Color.WHITE
	visual.position = Vector2.ZERO
	visual.rotation = 0.0
	visual.scale = Vector2.ONE
	_place_shadow(SizeKind.ENEMY)
	health_anchor.position = Vector2(0, 22)
	health_anchor.scale = Vector2.ONE
	status_effects.scale = Vector2.ONE
	_floating_text_count = 0
	overhead.position = Vector2(0, -385)
	for child: Node in visual.get_children():
		visual.remove_child(child)
		child.queue_free()
	_panda = preload("res://components/rigs/panda/panda_rig.tscn").instantiate() as PandaRig
	visual.add_child(_panda)
	_panda.approach_changed.connect(_on_approach_changed)
	visual.prepare(_panda)
	_panda.position -= _panda.transform * _panda.standing_point()
	_enemy_rig = null
	status_effects.clear()
	show_statuses()
	health_display.show()
	show_health(stats.max_health)
	set_aura(null)


func play_attack(skill: SkillData, destination: Vector2, speed: float = 1.0) -> void:
	_destination = destination
	if _destination != Vector2.INF:
		_destination.x += -174.0 if _panda != null else 220.0
	if _panda != null:
		_panda.play_skill(skill)
		await _panda.contact
	else:
		_enemy_rig.play_skill(skill, speed)
		await _enemy_rig.contact


func return_home() -> void:
	if fleeing:
		return
	var progress: float = _panda.approach_progress if _panda != null else _enemy_rig.approach_progress
	if progress > 0.0:
		await returned_home
	position = home_position
	_destination = Vector2.INF


func cast_anchor(skill: SkillData) -> Marker2D:
	if _panda != null:
		return _panda.spell_anchor if skill.panda_motion() == SkillData.Motion.CAST else null
	return _enemy_rig.spell_anchor if skill.motion == SkillData.Motion.CAST else null


func skill_origin(skill: SkillData) -> Vector2:
	var anchor: Marker2D = cast_anchor(skill)
	return transform * to_local(anchor.global_position) if anchor != null else effect_position()


func set_aura(data: AuraData) -> void:
	aura.display(data, _aura_frame)


func show_health(current: int) -> void:
	var lethal: bool = current == 0 and _health > 0
	_health = current
	health_display.display(current, _maximum_health)
	health_display.visible = current > 0 and not _is_pet
	if _enemy_rig != null and lethal:
		_play_defeat()
	if current == 0:
		if _panda != null:
			_panda.player.pause()
		aura.clear()
		status_effects.hide()


func show_defeated() -> void:
	show_health(0)
	status_effects.clear()


func show_statuses(shield_amount: int = 0, freeze_amount: int = 0,
		reflect_amount: int = 0, burn_turns: int = 0, poison_turns: int = 0, shield_capacity: int = 0) -> void:
	status_effects.display(shield_amount, freeze_amount, reflect_amount, burn_turns, poison_turns, shield_capacity)
	if _health <= 0:
		status_effects.hide()


func effect_position() -> Vector2:
	return position + _impact_offset * scale


func show_timed_statuses(effects: Array[BattleStatusEffect]) -> void:
	if _health > 0:
		status_effects.display_timed(effects)
	else:
		status_effects.clear()


func home_effect_position() -> Vector2:
	return home_position + _impact_offset * scale


func impact(text: String, color: Color, duration: float, blocked: bool = false,
		icon: Texture2D = null) -> void:
	var data: StatusTextData = StatusTextData.new()
	data.text = text
	data.color = color
	data.icon = icon
	_show_floating_text(STATUS_TEXT, data)
	if blocked:
		_show_impact_icon(icon, duration)
	_animate_fighter_reaction(color, duration, false)


func show_shield_absorption(duration: float) -> void:
	_show_impact_icon(SHIELD_ICON, duration)


func impact_damage(data: DamageTextData, duration: float) -> void:
	_show_floating_text(DAMAGE_TEXT, data)
	_animate_fighter_reaction(Color.WHITE, duration, true)


func reset_effects() -> void:
	_cancel_effects()
	status_effects.clear()


func set_formation(point: Vector2) -> void:
	home_position = point
	position = point


func arrive(duration: float = 0.22) -> void:
	visual.position.x = 65.0
	visual.modulate.a = 0.0
	_spawn = create_tween().set_parallel(true)
	_spawn.tween_property(visual, "position:x", 0.0, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_spawn.tween_property(visual, "modulate:a", 1.0, duration)

# --- Private ---

func _place_shadow(kind: SizeKind) -> void:
	var width: float = SHADOW_WIDTHS[kind]
	shadow.color = _ground_shadow_color
	shadow.scale = Vector2(1, GroundedSprite.FLATNESS) * (width / 240.0) / scale
	shadow.position = GroundedSprite.DRIFT * width / scale


func _play_defeat() -> void:
	fleeing = true
	await _enemy_rig.play_fright()
	if not fleeing:
		return
	_enemy_rig.run_away()
	var canvas: Transform2D = get_global_transform_with_canvas()
	var distance: float = (get_viewport_rect().end.x - canvas.origin.x) / canvas.x.length() + _frame.x * 0.65
	_escape = create_tween()
	_escape.tween_property(self, "position:x", position.x + distance * scale.x, distance / ESCAPE_SPEED)
	await _escape.finished
	hide()
	_enemy_rig.process_mode = Node.PROCESS_MODE_DISABLED
	fleeing = false
	escaped.emit()


func _show_impact_icon(icon: Texture2D, duration: float) -> void:
	var data: SpriteEffectData = SpriteEffectData.new()
	data.texture = icon
	data.color = Color(1, 1, 1, 0.72)
	data.duration = maxf(duration * 2.0, 0.45)
	data.size *= global_scale
	_show_effect(to_global(_impact_offset), SPRITE_EFFECT, data)


static func _size_kind(data: EnemyData, slot: int) -> SizeKind:
	if slot == Constants.BATTLE_PET_SLOT:
		return SizeKind.PET
	return SizeKind.BOSS if data.role == Constants.EnemyRole.BOSS else SizeKind.ENEMY


func _cancel_effects() -> void:
	_destination = Vector2.INF
	if _escape != null:
		_escape.kill()
	fleeing = false
	visual.reset()
	if _effect != null:
		_effect.kill()
	if _spawn != null:
		_spawn.kill()
	status_effects.hide()
	visual.position = Vector2.ZERO
	visual.rotation = 0.0
	visual.scale = Vector2.ONE
	visual.modulate = _tint


func _show_floating_text(scene: PackedScene, data: EffectData) -> void:
	var lane: int = _floating_text_count % FLOATING_TEXT_OFFSETS.size()
	_floating_text_count += 1
	_show_effect(to_global(_impact_offset) + FLOATING_TEXT_ORIGIN + FLOATING_TEXT_OFFSETS[lane], scene, data)


func _show_effect(point: Vector2, scene: PackedScene, data: EffectData) -> void:
	var pool: EffectPool = get_tree().get_first_node_in_group("effect_pool") as EffectPool
	if pool != null:
		pool.show(point, scene, data)


func _animate_fighter_reaction(color: Color, duration: float, hit: bool) -> void:
	if _effect != null:
		_effect.kill()
	visual.rotation = 0.0
	visual.modulate = _tint if hit else color.lightened(0.5)
	if hit:
		visual.play()
		if _enemy_rig != null:
			if _health > 0:
				_enemy_rig.hit()
			return
	duration = maxf(duration, 0.12)
	_effect = create_tween().set_parallel(true)
	visual.scale = Vector2(1.14, 0.87)
	_effect.tween_property(visual, "scale", Vector2.ONE, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_effect.tween_property(visual, "position:x", 12.0, duration * 0.2)
	_effect.tween_property(visual, "position:x", -8.0, duration * 0.2).set_delay(duration * 0.2)
	_effect.tween_property(visual, "position:x", 0.0, duration * 0.2).set_delay(duration * 0.4)
	_effect.tween_property(visual, "modulate", _tint, duration)
