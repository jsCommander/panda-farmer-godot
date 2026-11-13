class_name BattleFighter extends Node2D

# --- Signals ---

signal selected(slot: int)

# --- @onready ---

@onready var visual: Node2D = %Visual
@onready var answer_button: Button = %AnswerButton
@onready var health_display: HealthDisplay = %HealthDisplay
@onready var name_label: Label = %NameLabel
@onready var floating_label: Label = %FloatingLabel
@onready var shield: Polygon2D = %Shield
@onready var clickable: ClickableTrait = %ClickableTrait

# --- State ---

var home_position: Vector2
var _data: CombatantData
var _slot: int = -1
var _selectable: bool = false
var _idle: Tween
var _effect: Tween

# --- Lifecycle ---

func _ready() -> void:
	home_position = position
	answer_button.pressed.connect(_on_selected)
	clickable.clicked.connect(_on_selected)

# --- Handlers ---

func _on_selected() -> void:
	if _selectable:
		selected.emit(_slot)

# --- Public ---

func configure(data: CombatantData, slot: int) -> void:
	_cancel_effects()
	_data = data
	_slot = slot
	position = home_position
	modulate = Color.WHITE
	visual.position = Vector2.ZERO
	visual.rotation = 0.0
	visual.scale = Vector2.ONE
	visual.modulate = data.tint
	for child: Node in visual.get_children():
		visual.remove_child(child)
		child.queue_free()
	visual.add_child(data.rig_scene.instantiate())
	shield.hide()
	floating_label.hide()
	name_label.text = data.display_name if slot < 0 else ""
	answer_button.visible = slot >= 0
	if slot >= 0:
		answer_button.shortcut = LearningUtils.number_shortcut(slot)
	set_selectable(false)
	show_health(data.max_health)
	_idle = create_tween().set_loops()
	_idle.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_idle.tween_property(visual, "position:y", -5.0, 1.0 + slot * 0.1)
	_idle.tween_property(visual, "position:y", 0.0, 1.0 + slot * 0.1)


func set_option(entry: LearningEntry, enabled: bool) -> void:
	answer_button.modulate = Color.WHITE
	if entry != null:
		answer_button.text = "%d   %s" % [_slot + 1, entry.answer]
	answer_button.visible = entry != null
	set_selectable(enabled and entry != null)


func set_selectable(enabled: bool) -> void:
	_selectable = enabled and _slot >= 0
	answer_button.disabled = not _selectable
	clickable.input_pickable = _selectable
	if not _selectable:
		answer_button.release_focus()


func mark_answer(color: Color) -> void:
	answer_button.modulate = color.lightened(0.35)


func show_health(current: int) -> void:
	health_display.display(current, _data.max_health)
	if current == 0:
		set_selectable(false)
		answer_button.hide()
		visual.modulate.a = 0.2


func punch(duration: float) -> void:
	if _effect != null:
		_effect.kill()
	_effect = create_tween()
	_effect.tween_property(visual, "rotation", 0.16, duration * 0.3)
	_effect.tween_property(visual, "rotation", 0.0, duration * 0.7)


func impact(text: String, color: Color, duration: float, blocked: bool = false) -> void:
	if _effect != null:
		_effect.kill()
	shield.visible = blocked
	shield.color = Color(color, 0.72)
	floating_label.text = text
	floating_label.modulate = color
	floating_label.position.y = -230.0
	floating_label.show()
	visual.modulate = color.lightened(0.5)
	_effect = create_tween().set_parallel(true)
	_effect.tween_property(visual, "position:x", 12.0, duration * 0.2)
	_effect.tween_property(visual, "position:x", -8.0, duration * 0.2).set_delay(duration * 0.2)
	_effect.tween_property(visual, "position:x", 0.0, duration * 0.2).set_delay(duration * 0.4)
	_effect.tween_property(visual, "modulate", _data.tint, duration)
	_effect.tween_property(floating_label, "position:y", -270.0, duration * 2.0)
	_effect.chain().tween_callback(shield.hide)
	_effect.tween_property(floating_label, "modulate:a", 0.0, duration)


func reset_effects() -> void:
	_cancel_effects()

# --- Private ---

func _cancel_effects() -> void:
	if _idle != null:
		_idle.kill()
	if _effect != null:
		_effect.kill()
