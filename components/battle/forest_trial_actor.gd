class_name ForestTrialActor extends Node2D

# --- Constants ---

const HEALTH: PackedScene = preload("res://components/ui/ui_health_display.tscn")
const STATUS: PackedScene = preload("res://components/ui/fighter_status/ui_fighter_status.tscn")
const SHADOW: PackedScene = preload("res://components/effects/ground_shadow.tscn")

# --- State ---

var _sprite: Sprite2D
var _health: HealthDisplay
var _status: FighterStatus
var _motion: Tween
var _flash: Tween

# --- Lifecycle ---

func _ready() -> void:
	var shadow: Polygon2D = SHADOW.instantiate()
	shadow.scale *= 0.60
	add_child(shadow)
	_sprite = Sprite2D.new()
	add_child(_sprite)
	var health_anchor: Node2D = Node2D.new()
	health_anchor.position.y = 5.0
	health_anchor.scale = Vector2.ONE * 0.57
	add_child(health_anchor)
	_health = HEALTH.instantiate()
	health_anchor.add_child(_health)
	_status = STATUS.instantiate()
	_status.position.y = -159.0
	_status.scale = Vector2.ONE * 0.64
	add_child(_status)


# --- Public ---

func display(fighter: ForestTrial.Fighter) -> void:
	if fighter == null:
		hide()
		return
	show()
	var art: Texture2D = ForestTrial.ART[fighter.kind]
	if _sprite.texture != art:
		_sprite.texture = art
		var factor: float = minf(165.0 / art.get_width(), 170.0 / art.get_height())
		_sprite.scale = Vector2.ONE * factor
		_sprite.position.y = -0.5 * art.get_height() * factor
	_sprite.flip_h = fighter.ally and fighter.kind != ForestTrial.Kind.SPROUT
	_health.visible = fighter.hp > 0
	_health.display(fighter.hp, fighter.max_hp)
	_status.display(fighter.shield, 0, 0, 0, 0, ForestTrial.BARK_SHIELD)
	if fighter.hp <= 0:
		_status.hide()
	var base: Color = Color.WHITE if fighter.hp > 0 else Color(0.65, 0.65, 0.65, 0.42)
	modulate = base


func effect_position() -> Vector2:
	return _sprite.global_position


func cue_action(target_position: Vector2, healing: bool) -> void:
	if _motion != null:
		_motion.kill()
	var rest: float = -0.5 * _sprite.texture.get_height() * _sprite.scale.y
	_sprite.position = Vector2(0, rest)
	var approach: Vector2 = (target_position - position).limit_length(105.0) if not healing else Vector2(0, -23)
	_motion = create_tween().set_trans(Tween.TRANS_SINE)
	_motion.tween_property(_sprite, "position", _sprite.position + approach, 0.10)
	_motion.tween_property(_sprite, "position", Vector2(0, rest), 0.17)


func cue_impact(healing: bool) -> void:
	if _flash != null:
		_flash.kill()
	_flash = create_tween()
	_flash.tween_property(_sprite, "self_modulate", Color(1.45, 0.63, 0.63) if not healing else Color(0.78, 1.48, 0.76), 0.10)
	_flash.tween_property(_sprite, "self_modulate", Color.WHITE, 0.17)
