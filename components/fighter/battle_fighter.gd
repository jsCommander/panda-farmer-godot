class_name BattleFighter extends Node2D

# --- Signals ---

signal selected(slot: int)

# --- Exports ---

@export var health_scale: float = 1.0
@export var idle_height: float = 5.0
@export var attack_distance: float = 0.0

# --- @onready ---

@onready var visual: HitFlash = %Visual
@onready var answer_button: Button = %AnswerButton
@onready var health_display: HealthDisplay = %HealthDisplay
@onready var health_anchor: Node2D = %HealthAnchor
@onready var name_label: Label = %NameLabel
@onready var floating_feedback: HBoxContainer = %FloatingFeedback
@onready var floating_icon: TextureRect = %FloatingIcon
@onready var floating_label: Label = %FloatingLabel
@onready var shield: Polygon2D = %Shield
@onready var clickable: ClickableTrait = %ClickableTrait
@onready var overhead: Node2D = %Overhead
@onready var status_effects: FighterStatus = %StatusEffects
@onready var shadow: Polygon2D = %Shadow

# --- State ---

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
var _feedback: Tween
var _health: int = 0
var _spawn: Tween
var _illustrated_rig: IllustratedRig

# --- Lifecycle ---

func _ready() -> void:
	home_position = position
	health_anchor.scale = Vector2.ONE * health_scale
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

func configure(data: EnemyData, slot: int) -> void:
	_cancel_effects()
	_data = data
	_maximum_health = data.max_health
	_impact_offset = data.impact_offset
	_tint = data.tint
	_slot = slot
	shadow.color = Color(0.24, 0.35, 0.2, 0.13) if slot == Constants.BATTLE_PLAYER_SLOT else Color(0.08, 0.1, 0.08, 0.4)
	shadow.scale = data.shadow_scale
	position = home_position
	modulate = Color.WHITE
	visual.position = Vector2.ZERO
	visual.rotation = 0.0
	visual.scale = Vector2.ONE
	visual.modulate = data.tint
	overhead.position = data.overhead_offset
	shield.position = data.impact_offset
	for child: Node in visual.get_children():
		visual.remove_child(child)
		child.queue_free()
	var rig: Node2D = data.rig_scene.instantiate()
	visual.add_child(rig)
	visual.prepare(rig)
	_illustrated_rig = rig as IllustratedRig
	if _illustrated_rig != null:
		_illustrated_rig.configure(data.texture)
	shield.hide()
	status_effects.clear()
	show_statuses()
	floating_feedback.hide()
	name_label.text = data.display_name if slot < 0 else ""
	name_label.hide()
	health_display.show()
	answer_button.visible = slot >= 0
	if slot >= 0:
		answer_button.shortcut = LearningUtils.number_shortcut(slot)
	set_selectable(false)
	show_health(data.max_health)
	if idle_height > 0.0:
		_idle = create_tween().set_loops()
		_idle.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_idle.tween_property(visual, "position:y", -idle_height, 1.0 + slot * 0.1)
		_idle.tween_property(visual, "position:y", 0.0, 1.0 + slot * 0.1)


func configure_player(stats: CharacterData) -> void:
	_cancel_effects()
	_data = null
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
	shadow.color = Color(0.24, 0.35, 0.2, 0.13)
	shadow.scale = Vector2(1, 0.25)
	overhead.position = Vector2(0, -385)
	shield.position = Vector2(0, -120)
	for child: Node in visual.get_children():
		visual.remove_child(child)
		child.queue_free()
	var rig: Node2D = preload("res://components/rigs/panda_rig.tscn").instantiate()
	visual.add_child(rig)
	visual.prepare(rig)
	_illustrated_rig = null
	status_effects.clear()
	show_statuses()
	floating_feedback.hide()
	shield.hide()
	name_label.hide()
	answer_button.hide()
	health_display.show()
	set_selectable(false)
	show_health(stats.max_health)
	_idle = create_tween().set_loops()
	_idle.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_idle.tween_property(visual, "position:y", -5.0, 0.9)
	_idle.tween_property(visual, "position:y", 0.0, 0.9)


func set_option(entry: LearningEntry, enabled: bool) -> void:
	answer_button.modulate = Color.WHITE
	if entry != null:
		answer_button.text = entry.answer
		var font_size: int = 28 if entry.answer.length() > 18 else (30 if entry.answer.length() > 12 else 36)
		answer_button.add_theme_font_size_override("font_size", font_size)
	answer_button.visible = entry != null
	set_selectable(enabled and entry != null)


func set_selectable(enabled: bool) -> void:
	_selectable = enabled and _slot >= 0
	answer_button.disabled = not _selectable
	clickable.input_pickable = _selectable
	if not _selectable:
		answer_button.release_focus()


func set_boss_target(enabled: bool) -> void:
	shadow.visible = not enabled
	if enabled and _idle != null:
		_idle.kill()
		visual.position = Vector2.ZERO


func mark_answer(color: Color) -> void:
	answer_button.modulate = color.lightened(0.35)


func highlight_target(active: bool) -> void:
	shadow.color = Color(0.94, 0.71, 0.18, 0.8) if active else Color(0.08, 0.1, 0.08, 0.4)
	health_display.modulate = Color(1.0, 0.85, 0.32) if active else Color.WHITE


func show_health(current: int) -> void:
	_health = current
	health_display.display(current, _maximum_health)
	visual.modulate.a = _rest_alpha()
	if _illustrated_rig != null:
		_illustrated_rig.configure(_data.defeated_texture if current == 0 and _data.defeated_texture != null else _data.texture)
	if current == 0:
		status_effects.hide()
		set_selectable(false)
		answer_button.hide()
		if _data != null and _data.defeated_texture != null and _idle != null:
			_idle.kill()
			visual.position = Vector2.ZERO


func show_statuses(shield_amount: int = 0, freeze_amount: int = 0,
		reflect_amount: int = 0, hint_amount: int = 0, burn_turns: int = 0, poison_turns: int = 0) -> void:
	status_effects.display(shield_amount, freeze_amount, reflect_amount, hint_amount, burn_turns, poison_turns)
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
	shield.hide()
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
	if _effect != null:
		_effect.kill()
	if _attack != null:
		_attack.kill()
	if _feedback != null:
		_feedback.kill()
	visual.rotation = 0.0
	shield.visible = blocked
	shield.color = Color(color, 0.72)
	floating_label.text = text
	floating_icon.texture = icon
	floating_icon.visible = icon != null
	# Fade the icon and number together without tinting the white font shadow.
	floating_feedback.modulate = Color.WHITE
	floating_label.add_theme_color_override("font_color", color.darkened(0.25))
	floating_feedback.position.y = -190.0
	floating_feedback.show()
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
	_effect.tween_property(visual, "modulate", Color(_tint, _rest_alpha()), duration)
	# Counterattacks must not cancel the preceding block text's cleanup.
	var text_duration: float = maxf(duration * 2.0, 0.45)
	_feedback = create_tween().set_parallel(true)
	_feedback.tween_property(floating_feedback, "position:y", -210.0, text_duration)
	_feedback.tween_property(floating_feedback, "modulate:a", 0.0, text_duration * 0.5).set_delay(text_duration * 0.5)
	_feedback.chain().tween_callback(func() -> void:
		floating_feedback.hide()
		shield.hide())


func reset_effects() -> void:
	_cancel_effects()


func set_formation(point: Vector2, actor_scale: Vector2) -> void:
	home_position = point
	position = point
	scale = actor_scale


func arrive(duration: float = 0.22) -> void:
	visual.position.x = 65.0
	visual.modulate.a = 0.0
	_spawn = create_tween().set_parallel(true)
	_spawn.tween_property(visual, "position:x", 0.0, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_spawn.tween_property(visual, "modulate:a", 1.0, duration)

# --- Private ---

func _rest_alpha() -> float:
	return 0.2 if _health == 0 and (_data == null or _data.defeated_texture == null) else 1.0


func _cancel_effects() -> void:
	visual.reset()
	if _idle != null:
		_idle.kill()
	if _effect != null:
		_effect.kill()
	if _attack != null:
		_attack.kill()
	if _feedback != null:
		_feedback.kill()
	if _spawn != null:
		_spawn.kill()
	floating_feedback.hide()
	shield.hide()
	status_effects.hide()
	visual.position = Vector2.ZERO
	visual.rotation = 0.0
	visual.scale = Vector2.ONE
	visual.modulate = Color(_tint, _rest_alpha())
