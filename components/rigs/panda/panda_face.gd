@tool
extends Node2D

# --- Constants ---

const INK: Color = Color("160f0e")
const EYES: Array[Vector4] = [Vector4(229, 204, 60, 61), Vector4(354, 182, 36, 47)]

# --- Exports ---

@export var gaze: Vector2
@export var upper: Vector2
@export var lower: Vector2
@export var brow: Vector2
@export var jaw: float
@export var smile: float
@export var width: float
@export var teeth: float
@export var blink_period: float = 0.0

# --- State ---

var _blink_time: float = 0.0
var _blink: float = 0.0

# --- Lifecycle ---

func _process(delta: float) -> void:
	if blink_period > 0.0 and not Engine.is_editor_hint():
		_blink_time = fmod(_blink_time + delta, blink_period)
		var elapsed: float = _blink_time - blink_period * 0.5
		_blink = smoothstep(0.0, 0.1, elapsed) * (1.0 - smoothstep(0.13, 0.3, elapsed))
	else:
		_blink_time = 0.0
		_blink = 0.0
	queue_redraw()


func _draw() -> void:
	for side: int in 2:
		_eye(side)
	_mouth()

# --- Private ---

func _eye(side: int) -> void:
	var spec: Vector4 = EYES[side]
	var size: Vector2 = Vector2(spec.z, spec.w)
	var tilt: float = brow[side] * (1.0 if side == 0 else -1.0)
	draw_set_transform(Vector2(spec.x, spec.y), -0.19 if side == 0 else -0.38)
	var upper_lid: float = lerpf(upper[side], 1.0, _blink)
	var lower_lid: float = lerpf(lower[side], 0.78, _blink)
	var blink: float = smoothstep(.83, 1.0, upper_lid)
	var upper_edge: PackedVector2Array = []
	var lower_edge: PackedVector2Array = []
	var rim: PackedVector2Array = []
	var base: PackedVector2Array = []
	var brow_line: PackedVector2Array = []
	for i: int in 65:
		var x: float = (i - 32) / 32.0
		var r: float = sqrt(maxf(0.0, 1.0 - x*x))
		var seam: float = .12 * r + tilt * x * r
		var lid_height: float = -1.05 + upper_lid * 1.12 + tilt*x
		var high: float = lerpf(clampf(lid_height,-r,r*.25), seam, blink)
		var low: float = lerpf(r * (.86 - .58*lower_lid + .04*x), seam, blink)
		rim.append(size * Vector2(x,-r))
		base.append(size * Vector2(x,r))
		upper_edge.append(size * Vector2(x,clampf(high,-r,r)))
		lower_edge.append(size * Vector2(x,maxf(high,low)))
		if absf(x) < .76:
			brow_line.append(size * Vector2(x,(-1.14 if side == 0 else -1.02) + .13*x*x + tilt*x))
	var outline: PackedVector2Array = rim.duplicate()
	base.reverse()
	outline.append_array(base)
	draw_colored_polygon(outline, Color("806e68"))
	draw_polyline(outline, INK, 6.0, true)
	if blink < .99:
		var opening: PackedVector2Array = upper_edge.duplicate()
		lower_edge.reverse()
		opening.append_array(lower_edge.slice(1,lower_edge.size()-1))
		draw_colored_polygon(opening, Color.WHITE)
		var center: Vector2 = size * gaze
		var radius: float = size.y * .43
		_eye_disc(opening, center, radius, INK)
		_eye_disc(opening, center + radius * Vector2(-.34,-.06), radius * .26, Color.WHITE)
		_eye_disc(opening, center + radius * Vector2(.16,.42), radius * .12, Color.WHITE)
		draw_polyline(lower_edge, INK, 5.0, true)
	draw_polyline(upper_edge, INK, 7.0, true)
	draw_polyline(brow_line, INK, 8.0, true)


func _eye_disc(opening: PackedVector2Array, center: Vector2, radius: float, color: Color) -> void:
	var disc: PackedVector2Array = []
	for i: int in 32:
		disc.append(center + Vector2.from_angle(i * TAU / 32.0) * radius)
	for part: PackedVector2Array in Geometry2D.intersect_polygons(opening, disc):
		draw_colored_polygon(part, color)


func _mouth() -> void:
	draw_set_transform(Vector2(307, 311), -0.15)
	var top: PackedVector2Array = []
	var bottom: PackedVector2Array = []
	var lip: PackedVector2Array = []
	var tongue: PackedVector2Array = []
	var height: float = jaw * 71.0
	for step: int in 33:
		var x: float = (step - 16) / 16.0
		var curve: float = 1.0 - x*x
		var gap: float = height * pow(curve,0.72)
		var y: float = smile*18.0*curve - gap*0.23
		y -= maxf(0.0, smile) * x*x*x * 6.0
		var point: Vector2 = Vector2(x * width, y)
		top.append(point)
		bottom.insert(0,point + Vector2(0,gap))
		lip.insert(0,point + Vector2(0,gap*teeth))
		tongue.append(point + Vector2(0,gap*(1.0-.38*curve)))
	if height > 2:
		draw_colored_polygon(top+bottom,Color("562630"))
		if teeth > 0.04:
			draw_colored_polygon(top+lip,Color.WHITE)
		if teeth < 0.55:
			draw_colored_polygon(tongue+bottom,Color("ef877b"))
		draw_polyline(bottom,INK,7.0,true)
	draw_polyline(top,INK,7.0,true)
