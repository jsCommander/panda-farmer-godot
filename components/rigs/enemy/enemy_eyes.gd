@tool
class_name EnemyEyes extends Node2D

# --- @onready ---

@onready var eyes: Sprite2D = %EyesArt
@onready var pupils: Sprite2D = %PupilsArt
@onready var lids: Node2D = %Lids
@onready var near_tears: GPUParticles2D = %NearTears
@onready var far_tears: GPUParticles2D = %FarTears

# --- State ---

var lid: float = 0.0:
	set(value):
		lid = value
		lids.queue_redraw()
var gaze: float = 0.0:
	set(value):
		gaze = value
		if _paint != null:
			_paint.set_shader_parameter(&"gaze", _parts.glance * (value / 10.0))
			return
		pupils.position = (_parts.glance if is_processing() else Vector2(7.67, -1.53)) * (value / 10.0)
var worry: float = 0.0:
	set(value):
		worry = value
		lids.queue_redraw()
var _parts: BaseEnemyParts
var _paint: ShaderMaterial
var _blink_in: float
var _blink: float = 0.0
var _crying: bool = false
var _random: RandomNumberGenerator = RandomNumberGenerator.new()

# --- Lifecycle ---

func _ready() -> void:
	set_process(false)
	lids.draw.connect(_on_draw_lids)
	_blink_in = _random.randf_range(1.0, 5.0)


func _process(delta: float) -> void:
	_blink_in -= delta
	if _blink_in > 0.0:
		return
	var elapsed: float = -_blink_in
	_blink = smoothstep(0.0, 0.068, elapsed) * (1.0 - smoothstep(0.12, 0.22, elapsed))
	lids.queue_redraw()
	if elapsed >= 0.22:
		_blink_in = _random.randf_range(3.2, 6.5)

# --- Handlers ---

func _on_draw_lids() -> void:
	if _parts == null:
		return
	var amount: float = maxf(lid, _blink)
	if not _parts.full_canvas:
		if _paint != null:
			_paint.set_shader_parameter(&"closure", amount)
		return
	_draw_eye(_parts.near_eye, _parts.near_lids, amount, true)
	_draw_eye(_parts.far_eye, _parts.far_lids, amount, false)

# --- Public ---

func configure(parts: BaseEnemyParts) -> void:
	_parts = parts
	_paint = null
	eyes.material = null
	eyes.position = Vector2.ZERO
	pupils.texture = null
	lids.queue_redraw()
	eyes.texture = parts.eyes_texture
	if not parts.full_canvas:
		if parts.eyes_texture != null:
			_bind_paint(parts)
		return
	pupils.texture = parts.pupils_texture
	near_tears.position = _corner(parts.near_eye, 1.0)
	far_tears.position = _corner(parts.far_eye, -1.0)


func set_idle(active: bool) -> void:
	set_process(active and _parts.eyes_texture != null)
	if _blink > 0.0:
		_blink = 0.0
		_blink_in = _random.randf_range(3.2, 6.5)
		lids.queue_redraw()


func cry() -> void:
	_crying = true
	lids.queue_redraw()
	near_tears.emitting = true
	far_tears.emitting = true

# --- Private ---

func _bind_paint(parts: BaseEnemyParts) -> void:
	eyes.position = parts.eyes_offset
	_paint = ShaderMaterial.new()
	_paint.shader = preload("res://components/rigs/enemy/painted_eyes.gdshader")
	_paint.set_shader_parameter(&"skin", parts.lid_color)
	_paint.set_shader_parameter(&"sclera", parts.sclera_color)
	_paint.set_shader_parameter(&"has_pupils", parts.pupils_texture != null)
	_paint.set_shader_parameter(&"pupils", parts.pupils_texture)
	_paint.set_shader_parameter(&"pupil_origin", parts.pupils_offset - parts.eyes_offset)
	_paint.set_shader_parameter(&"eye_count", parts.eye_regions.size())
	var regions: PackedVector4Array = parts.eye_regions.duplicate()
	regions.resize(4)
	_paint.set_shader_parameter(&"regions", regions)
	eyes.use_parent_material = false
	eyes.material = _paint

func _corner(eye: Vector3, side: float) -> Vector2:
	return Vector2(eye.x, eye.y) + Vector2(0.82 * side, 0.47) * eye.z


func _draw_eye(eye: Vector3, pose: Vector3, amount: float, near: bool) -> void:
	var tilt: float = deg_to_rad(pose.z) * (1.0 - worry) * (1.0 - amount)
	if _crying:
		tilt = 0.48 if near else -0.48
	lids.draw_set_transform(Vector2(eye.x, eye.y), tilt)
	var resting: float = -0.12 if _crying else lerpf(pose.x, -1.0, worry)
	var lower: float = 0.55 if _crying else lerpf(pose.y, 1.0, worry)
	_draw_lid(eye.z, lerpf(resting, 0.22, amount), true)
	_draw_lid(eye.z, lerpf(lower, 0.22, amount), false)
	if _crying and amount > 0.5:
		var side: float = 1.0 if near else -1.0
		var pinch: float = smoothstep(0.5, 1.0, amount)
		var crease: PackedVector2Array = PackedVector2Array([
			Vector2(side * 0.76, 0.44) * eye.z,
			Vector2(side * 0.51, 0.22) * eye.z,
			Vector2(side * 0.32, 0.05) * eye.z,
			Vector2(side * 0.68, -0.15) * eye.z])
		lids.draw_polyline(crease, Color(Color.BLACK, pinch), 4.6, true)
	lids.draw_arc(Vector2.ZERO, eye.z, 0.0, TAU, 56, Color("100b0b"), 4.6, true)


func _draw_lid(radius: float, height: float, upper: bool) -> void:
	# Clip the round eye with a curved chord. Both lids share it at full closure.
	var side: float = -1.0 if upper else 1.0
	var angle: float = acos(height * side)
	if angle < 0.1:
		return
	var extent: float = sin(angle)
	var border: PackedVector2Array = PackedVector2Array()
	var edge: PackedVector2Array = PackedVector2Array()
	for i: int in 33:
		var t: float = i / 16.0 - 1.0
		border.append(Vector2(sin(t * angle), side * cos(t * angle)) * radius)
		var curve: float = (-0.19 if _crying else 0.09) * extent * extent * (1.0 - t * t)
		edge.append(Vector2(-t * extent, height + curve) * radius)
	border.append_array(edge.slice(1, -1))
	lids.draw_colored_polygon(border, _parts.lid_color)
	lids.draw_polyline(edge, Color.BLACK, 7.67 if _crying else 5.37, true)
