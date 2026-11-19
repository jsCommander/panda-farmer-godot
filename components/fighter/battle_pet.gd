class_name BattlePet extends Node2D

# --- Constants ---

const AURA_HEIGHTS: Array[float] = [80.0, 115.0, 150.0]
const SHADOW_SCALES: Array[Vector2] = [Vector2(0.55, 0.14), Vector2(0.8, 0.18), Vector2(1.0, 0.22)]

# --- @onready ---

@onready var artwork: Sprite2D = %Artwork
@onready var visual: Node2D = %Visual
@onready var shadow: Polygon2D = %Shadow
@onready var aura: Sprite2D = %Aura
@onready var health_display: HealthDisplay = %HealthDisplay

# --- State ---

var _motion: Tween
var _flash: Tween
var _maximum_health: int = 0
var _effect_height: float = 80.0

# --- Lifecycle ---

func _process(delta: float) -> void:
	if aura.visible:
		aura.rotation += delta * 0.9

# --- Public ---

func display(state: BattlePetState) -> void:
	visible = state != null and state.actor.health > 0
	if not visible:
		return
	_maximum_health = state.actor.data.max_health
	_effect_height = AURA_HEIGHTS[state.form]
	show_health(state.actor.health)
	artwork.texture = state.data.forms[state.form].texture
	shadow.scale = SHADOW_SCALES[state.form]
	var boosted: bool = state.actor.stat_modifier(Constants.CombatStat.STRENGTH) > 0
	aura.visible = boosted
	aura.position.y = -AURA_HEIGHTS[state.form]


func show_health(current: int) -> void:
	health_display.display(current, _maximum_health)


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
	aura.hide()
	hide()
