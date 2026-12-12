class_name BattleFighter extends Node2D

# --- Enums ---

enum SizeKind { ENEMY, PET, BOSS }

# --- Constants ---

const FRAMES: Array[Vector2] = [Vector2(220, 160), Vector2(180, 140), Vector2(760, 480)]
const ART_SCALES: Array[float] = [1.0 / 3.0, 1.0 / 3.0, 1.0]
const AURA_FRAMES: Array[Vector2] = [Vector2(260, 190), Vector2(220, 170), Vector2(600, 520)]
const HEALTH_SCALES: Array[float] = [0.68, 0.6, 0.8]
const SHADOW_SCALES: Array[Vector2] = [Vector2(0.7, 0.17), Vector2(0.45, 0.11), Vector2(1.8, 0.35)]
const PLAYER_SHADOW_SCALE: Vector2 = Vector2(0.83, 0.2)
const SHADOW_DIAMETER: float = 240.0
const PLAYER_SHADOW_OVERLAP: float = 12.0
const MAX_SHADOW_OVERLAP: float = 16.0
const STATUS_SCALE: float = 0.68
const OVERHEAD_GAP: float = 12.0
const HEALTH_OFFSET: Vector2 = Vector2(0, 10)
const FLOATING_TEXT_ORIGIN: Vector2 = Vector2(140, -40)
const FLOATING_TEXT_OFFSETS: Array[Vector2] = [Vector2.ZERO, Vector2(34, -30), Vector2(68, 0)]
const DAMAGE_TEXT: PackedScene = preload("res://components/ui/effects/ui_damage_text.tscn")
const STATUS_TEXT: PackedScene = preload("res://components/ui/effects/ui_status_text.tscn")
const SPRITE_EFFECT: PackedScene = preload("res://components/effects/sprite_effect.tscn")
const SHIELD_ICON: Texture2D = preload("res://assets/battle/icons/skills/shield.png")

# --- Signals ---

signal selected(slot: int)

# --- Exports ---

@export var idle_height: float = 5.0
@export var attack_distance: float = 0.0

# --- @onready ---

@onready var visual: HitFlash = %Visual
@onready var answer_button: Button = %AnswerButton
@onready var health_display: HealthDisplay = %HealthDisplay
@onready var health_anchor: Node2D = %HealthAnchor
@onready var name_label: Label = %NameLabel
@onready var clickable: ClickableTrait = %ClickableTrait
@onready var overhead: Node2D = %Overhead
@onready var status_effects: FighterStatus = %StatusEffects
@onready var shadow: Polygon2D = %Shadow
@onready var _ground_shadow_color: Color = shadow.color
@onready var click_shape: CollisionShape2D = %ClickShape
@onready var aura: FighterAura = %Aura

# --- State ---

var _panda_rig: PandaRig
var home_position: Vector2
var _data: EnemyData
var _maximum_health: int = 1
var _impact_offset: Vector2 = Vector2(0, -120)
var _tint: Color = Color.WHITE
var _slot: int = -1
var _selectable: bool = false
var _idle: Tween
var _effect: Tween
var _attack: Tween
var _floating_text_count: int = 0
var _health: int = 0
var _spawn: Tween
var _illustrated_rig: IllustratedRig
var _frame: Vector2
var _art_scale: float = 1.0
var _aura_frame: Vector2 = Vector2(300, 400)
var _resting_shadow_scale: Vector2
var _defeated_pose: bool = false

# --- Lifecycle ---

func _ready() -> void:
	home_position = position
	# Keep keyboard input, but never show Godot's automatic shortcut tooltip.
	answer_button.shortcut_in_tooltip = false
	answer_button.tooltip_text = ""
	answer_button.pressed.connect(_on_selected)
	clickable.clicked.connect(_on_selected)

# --- Handlers ---

func _on_selected() -> void:
	if _selectable:
		selected.emit(_slot)

# --- Public ---

static func boss_arrival_position(ground: Vector2) -> Vector2:
	return ground + Vector2(0, -FRAMES[SizeKind.BOSS].y * 0.5)


static func source_artwork_size(data: EnemyData, slot: int) -> Vector2i:
	var kind: SizeKind = _size_kind(data, slot)
	return Vector2i((FRAMES[kind] / ART_SCALES[kind]).round())


func configure(data: EnemyData, slot: int, pet_form: int = 0) -> void:
	_cancel_effects()
	_data = data
	_maximum_health = data.max_health
	var size_kind: SizeKind = _size_kind(data, slot)
	_frame = FRAMES[size_kind]
	_art_scale = ART_SCALES[size_kind]
	_aura_frame = AURA_FRAMES[size_kind]
	var form_scale: float = 1.0
	if size_kind == SizeKind.PET:
		form_scale = Constants.PET_FORM_HEIGHTS[pet_form] / FRAMES[SizeKind.PET].y
		_frame *= form_scale
		_art_scale *= form_scale
		_aura_frame *= form_scale
	_impact_offset = Vector2(0, -_frame.y * 0.5)
	_tint = data.tint
	_slot = slot
	scale = Vector2.ONE
	_resting_shadow_scale = SHADOW_SCALES[size_kind] * form_scale
	_reset_ground_shadow()
	_defeated_pose = false
	health_anchor.position = HEALTH_OFFSET
	health_anchor.scale = Vector2.ONE * HEALTH_SCALES[size_kind]
	status_effects.scale = Vector2.ONE * STATUS_SCALE
	_floating_text_count = 0
	click_shape.position = _impact_offset
	click_shape.scale = _frame / Vector2(280, 260)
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
	var rig: Node2D = data.rig_scene.instantiate()
	visual.add_child(rig)
	visual.prepare(rig)
	_illustrated_rig = rig as IllustratedRig
	if _illustrated_rig != null:
		_illustrated_rig.configure(data.texture, _frame, _art_scale)
		_fit_illustrated_shadow(false)
	status_effects.clear()
	show_statuses()
	name_label.text = data.display_name if slot < 0 else ""
	name_label.hide()
	health_display.show()
	answer_button.hide()
	set_selectable(false)
	show_health(data.max_health)
	set_aura(data.aura)
	if idle_height > 0.0:
		_idle = create_tween().set_loops()
		_idle.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_idle.tween_property(visual, "position:y", -idle_height, 1.0 + slot * 0.1)
		_idle.tween_property(visual, "position:y", 0.0, 1.0 + slot * 0.1)


func configure_player(stats: CharacterData) -> void:
	_cancel_effects()
	_data = null
	_aura_frame = Vector2(300, 400)
	_maximum_health = stats.max_health
	_impact_offset = Vector2(0, -120)
	_tint = Color.WHITE
	_slot = -1
	position = home_position
	modulate = Color.WHITE
	visual.modulate = Color.WHITE
	visual.position = Vector2.ZERO
	visual.rotation = 0.0
	visual.scale = Vector2.ONE
	_resting_shadow_scale = PLAYER_SHADOW_SCALE
	_reset_ground_shadow()
	_defeated_pose = false
	health_anchor.position = Vector2(0, 22)
	health_anchor.scale = Vector2.ONE
	status_effects.scale = Vector2.ONE
	_floating_text_count = 0
	overhead.position = Vector2(0, -385)
	for child: Node in visual.get_children():
		visual.remove_child(child)
		child.queue_free()
	_panda_rig = preload("res://components/rigs/panda_rig.tscn").instantiate() as PandaRig
	visual.add_child(_panda_rig)
	visual.prepare(_panda_rig)
	shadow.position = _panda_rig.transform * _panda_rig.standing_point() - Vector2(0.0, PLAYER_SHADOW_OVERLAP)
	_illustrated_rig = null
	status_effects.clear()
	show_statuses()
	name_label.hide()
	answer_button.hide()
	health_display.show()
	set_selectable(false)
	show_health(stats.max_health)
	set_aura(null)
	_idle = create_tween().set_loops()
	_idle.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_idle.tween_property(visual, "position:y", -5.0, 0.9)
	_idle.tween_property(visual, "position:y", 0.0, 0.9)


func set_selectable(enabled: bool) -> void:
	_selectable = enabled and _slot >= 0 and _health > 0
	answer_button.disabled = not _selectable
	clickable.input_pickable = _selectable
	if not _selectable:
		answer_button.release_focus()


func set_aura(data: AuraData) -> void:
	aura.display(data, _aura_frame)


func set_boss_target(enabled: bool) -> void:
	shadow.visible = not enabled
	if enabled and _idle != null:
		_idle.kill()
		visual.position = Vector2.ZERO


func mark_answer(color: Color) -> void:
	answer_button.modulate = color.lightened(0.35)


func highlight_target(active: bool) -> void:
	shadow.color = Color(0.94, 0.71, 0.18, 0.8) if active else _ground_shadow_color
	health_display.modulate = Color(1.0, 0.85, 0.32) if active else Color.WHITE


func show_health(current: int) -> void:
	_health = current
	health_display.display(current, _maximum_health)
	health_display.visible = current > 0
	if _illustrated_rig != null:
		_update_ground_pose(current == 0 and _data.defeated_texture != null)
	if current == 0:
		aura.clear()
		status_effects.hide()
		set_selectable(false)
		answer_button.hide()
		if _idle != null:
			_idle.kill()
			visual.position = Vector2.ZERO


func show_defeated() -> void:
	_cancel_effects()
	show_health(0)
	status_effects.clear()
	name_label.hide()
	show()


func show_statuses(shield_amount: int = 0, freeze_amount: int = 0,
		reflect_amount: int = 0, burn_turns: int = 0, poison_turns: int = 0, shield_capacity: int = 0) -> void:
	status_effects.display(shield_amount, freeze_amount, reflect_amount, burn_turns, poison_turns, shield_capacity)
	if _health <= 0:
		status_effects.hide()


func effect_position() -> Vector2:
	return position + _impact_offset * scale


func show_stat_statuses(effects: Array[BattleStatusEffect]) -> void:
	show_timed_statuses(effects)


func show_timed_statuses(effects: Array[BattleStatusEffect]) -> void:
	if _health > 0:
		status_effects.display_timed(effects)
	else:
		status_effects.clear()


func home_effect_position() -> Vector2:
	return home_position + _impact_offset * scale


func home_status_position() -> Vector2:
	return home_position + overhead.position * scale


func punch(duration: float) -> void:
	if _attack != null:
		_attack.kill()
	_attack = create_tween()
	if not is_zero_approx(attack_distance):
		visual.position.x = 0.0
		_attack.tween_property(visual, "position:x", attack_distance, duration * 0.4).set_trans(Tween.TRANS_QUAD)
		_attack.tween_property(visual, "position:x", 0.0, duration * 0.6).set_trans(Tween.TRANS_QUAD)
	else:
		_attack.tween_property(visual, "rotation", 0.16, duration * 0.3)
		_attack.tween_property(visual, "rotation", 0.0, duration * 0.7)


func flash_visual() -> void:
	visual.play()


func impact(text: String, color: Color, duration: float, blocked: bool = false,
		icon: Texture2D = null, hit: bool = false) -> void:
	var data: StatusTextData = StatusTextData.new()
	data.text = text
	data.color = color
	data.icon = icon
	_show_floating_text(STATUS_TEXT, data)
	if blocked:
		_show_impact_icon(icon, duration)
	_animate_fighter_reaction(color, duration, hit)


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

func _update_ground_pose(defeated: bool) -> void:
	if defeated == _defeated_pose:
		return
	_defeated_pose = defeated
	var pose_scale: float = _data.defeated_scale if defeated else 1.0
	_illustrated_rig.configure(_data.defeated_texture if defeated else _data.texture,
		_frame * pose_scale, _art_scale * pose_scale)
	_fit_illustrated_shadow(defeated)


func _fit_illustrated_shadow(defeated: bool) -> void:
	var footprint: Rect2 = _illustrated_rig.ground_contact(defeated)
	var overlap: float = minf(footprint.size.y * 0.5, MAX_SHADOW_OVERLAP)
	shadow.position = Vector2(footprint.get_center().x, footprint.end.y - overlap)
	var width: float = footprint.size.x / SHADOW_DIAMETER
	shadow.scale = Vector2(width, _resting_shadow_scale.y * 0.8) if defeated \
		else Vector2(maxf(width, _resting_shadow_scale.x), _resting_shadow_scale.y)


func _reset_ground_shadow() -> void:
	shadow.color = _ground_shadow_color
	shadow.position = Vector2.ZERO
	shadow.scale = _resting_shadow_scale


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
	visual.reset()
	if _idle != null:
		_idle.kill()
	if _effect != null:
		_effect.kill()
	if _attack != null:
		_attack.kill()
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
	if _attack != null:
		_attack.kill()
	visual.rotation = 0.0
	visual.modulate = _tint if hit else color.lightened(0.5)
	if hit:
		visual.play()
	duration = maxf(duration, 0.12)
	_effect = create_tween().set_parallel(true)
	visual.scale = Vector2(1.14, 0.87)
	_effect.tween_property(visual, "scale", Vector2.ONE, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_effect.tween_property(visual, "position:x", 12.0, duration * 0.2)
	_effect.tween_property(visual, "position:x", -8.0, duration * 0.2).set_delay(duration * 0.2)
	_effect.tween_property(visual, "position:x", 0.0, duration * 0.2).set_delay(duration * 0.4)
	_effect.tween_property(visual, "modulate", _tint, duration)
