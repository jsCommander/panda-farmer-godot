class_name DamageText extends BasePooledEffect

# --- Constants ---

const RISE_DURATION: float = 0.20
const HOLD_DURATION: float = 0.38
const FALL_DURATION: float = 0.32
const RISE: Vector2 = Vector2(4, -76)
const FALL: Vector2 = Vector2(8, 112)
const MAX_TILT: float = 0.18
const DAMAGE_STYLES: Dictionary[Constants.DamageSymbol, StringName] = {
	Constants.DamageSymbol.PHYSICAL: &"PhysicalDamage",
	Constants.DamageSymbol.MAGICAL: &"MagicalDamage",
	Constants.DamageSymbol.POISON: &"PoisonDamage",
	Constants.DamageSymbol.FIRE: &"FireDamage",
	Constants.DamageSymbol.BLEEDING: &"BleedingDamage",
	Constants.DamageSymbol.WATER: &"WaterDamage",
	Constants.DamageSymbol.ICE: &"IceDamage",
	Constants.DamageSymbol.LIGHTNING: &"LightningDamage",
	Constants.DamageSymbol.WIND: &"WindDamage",
}

# --- @onready ---

@onready var motion: Node2D = %Motion
@onready var content: Node2D = %Content
@onready var row: HBoxContainer = %Row
@onready var icon: TextureRect = %Icon
@onready var amount: Label = %Amount

# --- State ---

var _motion: Tween

# --- Lifecycle ---

func _exit_tree() -> void:
	if _motion != null:
		_motion.kill()

# --- Handlers ---

func _on_motion_finished() -> void:
	_finish()

# --- Public ---

func play(data: EffectData) -> void:
	process_mode = Node.PROCESS_MODE_INHERIT
	var damage: DamageTextData = data as DamageTextData
	assert(damage != null, "DamageText requires DamageTextData.")
	assert(damage.number >= 0 and DAMAGE_STYLES.has(damage.damage_type),
		"DamageTextData requires a non-negative number and a resolved damage_type.")
	amount.text = "−%d" % damage.number
	amount.theme_type_variation = DAMAGE_STYLES[damage.damage_type]
	icon.texture = SkillText.DAMAGE_ICONS[damage.damage_type]
	icon.show()
	row.size = row.get_combined_minimum_size()
	row.position = -row.size * 0.5
	_motion = _create_animation()
	_motion.finished.connect(_on_motion_finished)
	show()


func cancel() -> void:
	if _motion != null:
		_motion.kill()
		_motion = null
	_reset_visuals()
	hide()
	process_mode = Node.PROCESS_MODE_DISABLED


# --- Private ---

func _create_animation() -> Tween:
	content.scale = Vector2.ONE * 0.65
	content.rotation = -0.14
	var animation: Tween = create_tween().set_parallel(true)
	animation.tween_property(motion, "position", RISE, RISE_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	animation.tween_property(content, "scale", Vector2.ONE * 1.24, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	animation.tween_property(content, "scale", Vector2.ONE, 0.12).set_delay(0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	animation.tween_property(content, "rotation", 0.0, RISE_DURATION)
	animation.chain().tween_method(_shiver, 0.0, 1.0, HOLD_DURATION)
	animation.chain().tween_property(motion, "position", RISE + FALL, FALL_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	animation.parallel().tween_property(content, "rotation", MAX_TILT, FALL_DURATION)
	animation.parallel().tween_property(content, "scale", Vector2.ONE * 0.84, FALL_DURATION)
	# Stay opaque for the whole readable hold; disappear only near the end of the fall.
	animation.parallel().tween_property(self, "modulate:a", 0.0, FALL_DURATION * 0.5).set_delay(FALL_DURATION * 0.5)
	return animation


func _reset_visuals() -> void:
	modulate = Color.WHITE
	motion.transform = Transform2D.IDENTITY
	content.transform = Transform2D.IDENTITY
	amount.text = ""
	amount.theme_type_variation = &""
	icon.texture = null
	icon.hide()
	row.size = Vector2.ZERO
	row.position = Vector2.ZERO


func _shiver(progress: float) -> void:
	var wave: float = sin(progress * TAU * 3.0) * (1.0 - progress * 0.5)
	content.position.x = wave * 3.0
	content.rotation = wave * 0.045
