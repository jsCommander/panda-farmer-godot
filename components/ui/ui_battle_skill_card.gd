class_name BattleSkillCard extends Button

# --- Signals ---

signal highlighted(card: BattleSkillCard, active: bool)

# --- @onready ---

@onready var artwork: Control = %Artwork
@onready var frame: TextureRect = %Frame
@onready var skill_icon: TextureRect = %SkillIcon
@onready var charge_overlay: TextureRect = %ChargeOverlay
@onready var card_material: ShaderMaterial = charge_overlay.material as ShaderMaterial
@onready var frame_material: ShaderMaterial = frame.material as ShaderMaterial

# --- State ---

var slot: int = 0
var raised: bool = false
var ready_to_use: bool = false
var _motion: Tween
var _feedback: Tween
var _configured: bool = false
var _threshold: int = 1
var _charge_motion: Tween

# --- Lifecycle ---

func _ready() -> void:
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	focus_entered.connect(_on_focus_entered)
	focus_exited.connect(_on_focus_exited)
	artwork.pivot_offset = size * Vector2(0.5, 1.0)


func _has_point(point: Vector2) -> bool:
	# Keep the resting touch area as the artwork lifts; its raised portion is clickable too.
	return Rect2(Vector2.ZERO, size).has_point(point) or (is_instance_valid(artwork) \
		and Rect2(Vector2.ZERO, artwork.size).has_point(artwork.get_transform().affine_inverse() * point))

# --- Handlers ---

func _on_mouse_entered() -> void:
	highlighted.emit(self, true)


func _on_mouse_exited() -> void:
	if not has_focus():
		highlighted.emit(self, false)


func _on_focus_entered() -> void:
	highlighted.emit(self, true)


func _on_focus_exited() -> void:
	if not is_hovered():
		highlighted.emit(self, false)

# --- Public ---

func configure(prepared: SkillData.Prepared, rule: SkillSlotData, charge: int, usable: bool) -> void:
	var skill: SkillData = prepared.data
	var was_ready: bool = ready_to_use
	_threshold = rule.threshold
	ready_to_use = charge >= rule.threshold
	disabled = not usable
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if usable else Control.CURSOR_ARROW
	skill_icon.texture = prepared.icon_texture
	frame_material.set_shader_parameter("frame_color", RarityFrame.color_for(skill.rarity))
	_show_charge(charge)
	# Battle cards are intentionally icon-only; detailed information stays in the shop.
	tooltip_text = ""
	accessibility_name = "%s. %s" % [skill.display_name,
		"Применить" if usable else ("Готово" if ready_to_use else "%s. Осталось: %d" % [SkillText.trigger(rule), rule.threshold - charge])]
	if ready_to_use and not was_ready and _configured:
		flash()
	_configured = true


func set_raised(active: bool) -> void:
	if raised == active:
		return
	raised = active
	if _motion != null:
		_motion.kill()
	_motion = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_motion.tween_property(artwork, "position", Vector2(0, -26) if active else Vector2.ZERO, 0.16)
	_motion.tween_property(artwork, "scale", Vector2(1.045, 1.045) if active else Vector2.ONE, 0.16)


func flash() -> void:
	if _feedback != null:
		_feedback.kill()
	artwork.modulate = Color(1.22, 1.15, 0.85)
	_feedback = create_tween()
	_feedback.tween_property(artwork, "modulate", Color.WHITE, 0.32)


func lock(charge: int) -> void:
	var was_ready: bool = ready_to_use
	disabled = true
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	set_raised(false)
	ready_to_use = charge >= _threshold
	_show_charge(charge)
	if ready_to_use and not was_ready and _configured:
		flash()

# --- Private ---

func _show_charge(charge: int) -> void:
	var progress: float = clampf(float(charge) / maxi(1, _threshold), 0.0, 1.0)
	if _charge_motion != null:
		_charge_motion.kill()
	if not _configured:
		card_material.set_shader_parameter("progress", progress)
		return
	_charge_motion = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_charge_motion.tween_property(card_material, "shader_parameter/progress", progress, 0.18)
