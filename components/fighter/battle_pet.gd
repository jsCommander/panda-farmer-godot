class_name BattlePet extends Node2D

# --- Constants ---

const EFFECT_HEIGHTS: Array[float] = [80.0, 115.0, 150.0]
const SHADOW_SCALES: Array[Vector2] = [Vector2(0.55, 0.14), Vector2(0.8, 0.18), Vector2(1.0, 0.22)]
const STATUS_HEIGHTS: Array[float] = [260.0, 330.0, 400.0]

# --- @onready ---

@onready var artwork: Sprite2D = %Artwork
@onready var visual: Node2D = %Visual
@onready var shadow: Polygon2D = %Shadow
@onready var ailment_effect: AilmentEffect = %AilmentEffect
@onready var health_display: HealthDisplay = %HealthDisplay
@onready var status_effects: FighterStatus = %StatusEffects

# --- State ---

var _motion: Tween
var _flash: Tween
var _maximum_health: int = 0
var _effect_height: float = 80.0

# --- Public ---

func display(state: BattlePetState) -> void:
	visible = state != null and state.actor.health > 0
	if not visible:
		status_effects.clear()
		ailment_effect.clear()
		return
	_maximum_health = state.actor.data.max_health
	_effect_height = EFFECT_HEIGHTS[state.form]
	show_health(state.actor.health)
	artwork.texture = state.data.forms[state.form].texture
	shadow.scale = SHADOW_SCALES[state.form]
	ailment_effect.position.y = -EFFECT_HEIGHTS[state.form]
	status_effects.position.y = -STATUS_HEIGHTS[state.form]
	show_timed_statuses(state.actor.timed_statuses())


func show_health(current: int) -> void:
	health_display.display(current, _maximum_health)
	if current <= 0:
		status_effects.clear()
		ailment_effect.clear()


func show_timed_statuses(effects: Array[BattleStatusEffect]) -> void:
	status_effects.display_timed(effects)
	ailment_effect.display_timed(effects)


func effect_position() -> Vector2:
	return position + Vector2(0, -_effect_height) * scale


func impact(color: Color, duration: float) -> void:
	if _flash != null:
		_flash.kill()
	artwork.modulate = color.lightened(0.5)
	_flash = create_tween()
	_flash.tween_property(artwork, "modulate", Color.WHITE, duration)


func strike(duration: float) -> void:
	if _motion != null:
		_motion.kill()
	visual.position.x = 0.0
	_motion = create_tween()
	_motion.tween_property(visual, "position:x", 52.0, duration * 0.4).set_trans(Tween.TRANS_QUAD)
	_motion.tween_property(visual, "position:x", 0.0, duration * 0.6).set_trans(Tween.TRANS_QUAD)


func reset() -> void:
	if _motion != null:
		_motion.kill()
	if _flash != null:
		_flash.kill()
	artwork.modulate = Color.WHITE
	visual.position.x = 0.0
	ailment_effect.clear()
	status_effects.clear()
	hide()
