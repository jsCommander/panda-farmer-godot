class_name EquipmentFitFixture extends Node2D

class Measurement extends RefCounted:
	# --- State ---

	var issues: PackedStringArray = []
	var outside: PackedVector2Array = PackedVector2Array()
	var face_overlap: PackedVector2Array = PackedVector2Array()
	var below_ground: PackedVector2Array = PackedVector2Array()
	var contact_pixels: int = 0
	var contact_area: int = 0

	# --- Public ---

	func coverage() -> float:
		return float(contact_pixels) / float(contact_area)

# --- Constants ---

const ALPHA_THRESHOLD: float = 0.5
const MIN_HEAD_COVERAGE: float = 0.9
const MIN_HAND_COVERAGE: float = 0.2
const REPORT_SIZE: Vector2i = Vector2i(600, 800)
const REPORT_ORIGIN: Vector2 = Vector2(300, 410)

# --- @onready ---

@onready var rig: PandaRig = %PandaRig
@onready var head_allowed: Polygon2D = %HeadAllowedArea
@onready var head_seat: Polygon2D = %HeadSeatArea
@onready var hand_allowed: Polygon2D = %HandAllowedArea
@onready var hand_grip: Polygon2D = %HandGripArea
@onready var paw: Sprite2D = rig.get_node("RightHand") as Sprite2D
@onready var face_parts: Array[Sprite2D] = [rig.get_node("EyesBackground") as Sprite2D, rig.get_node("Mouth") as Sprite2D]

# --- State ---

var _head_contact: PackedVector2Array = PackedVector2Array()
var _hand_contact: PackedVector2Array = PackedVector2Array()
var _face: PackedVector2Array = PackedVector2Array()

# --- Lifecycle ---

func _ready() -> void:
	_head_contact = _zone_samples(head_seat)
	var paw_image: Image = paw.texture.get_image()
	var to_paw: Transform2D = _to_pixels(paw, paw_image)
	for point: Vector2 in _zone_samples(hand_grip):
		if _opaque(paw_image, to_paw * point):
			_hand_contact.append(point)
	for part: Sprite2D in face_parts:
		_face.append_array(_opaque_points(part))
	assert(not _head_contact.is_empty() and not _hand_contact.is_empty(),
		"equipment_fit.tscn: the forehead and grip zones must contain real contact samples; the grip must overlap the paw.")

# --- Public ---

func measure(slot: Constants.EquipmentSlotKind) -> Measurement:
	var result: Measurement = Measurement.new()
	var is_head: bool = slot == Constants.EquipmentSlotKind.HEAD
	var sprite: Sprite2D = rig.head_item if is_head else rig.hand_item
	assert(sprite.texture != null, "Equip an item on the real PandaRig before measuring its fit.")
	var image: Image = sprite.texture.get_image()
	var to_pixels: Transform2D = _to_pixels(sprite, image)
	var allowed: PackedVector2Array = _zone_polygon(head_allowed if is_head else hand_allowed)
	var ground: float = to_local(rig.to_global(rig.standing_point())).y
	for point: Vector2 in _opaque_points(sprite):
		if not Geometry2D.is_point_in_polygon(point, allowed):
			result.outside.append(point)
		if point.y > ground:
			result.below_ground.append(point)
	for point: Vector2 in _face:
		if _opaque(image, to_pixels * point):
			result.face_overlap.append(point)
	var contact: PackedVector2Array = _head_contact if is_head else _hand_contact
	result.contact_area = contact.size()
	for point: Vector2 in contact:
		if _opaque(image, to_pixels * point):
			result.contact_pixels += 1
	if not result.outside.is_empty():
		result.issues.append("%d opaque texels outside the shared allowed zone" % result.outside.size())
	if not result.face_overlap.is_empty():
		result.issues.append("%d opaque face pixels covered" % result.face_overlap.size())
	if not result.below_ground.is_empty():
		result.issues.append("%d opaque texels below the soles" % result.below_ground.size())
	if is_head and result.coverage() < MIN_HEAD_COVERAGE:
		result.issues.append("forehead coverage %.1f%%; requires at least %.1f%%" % [result.coverage() * 100.0, MIN_HEAD_COVERAGE * 100.0])
	elif not is_head and result.coverage() < MIN_HAND_COVERAGE:
		result.issues.append("paw coverage %.1f%% (%d pixels); requires at least %.1f%%" % [result.coverage() * 100.0, result.contact_pixels, MIN_HAND_COVERAGE * 100.0])
	return result


func report(result: Measurement, show_zones: bool = true) -> Image:
	var image: Image = Image.create(REPORT_SIZE.x, REPORT_SIZE.y, false, Image.FORMAT_RGBA8)
	image.fill(Color("f2f2ed"))
	_paint_children(image, rig)
	if show_zones:
		for zone: Polygon2D in [head_allowed, hand_allowed, head_seat, hand_grip]:
			for point: Vector2 in _zone_samples(zone):
				_blend(image, point, zone.color)
			var polygon: PackedVector2Array = _zone_polygon(zone)
			for index: int in polygon.size():
				_line(image, polygon[index], polygon[(index + 1) % polygon.size()], Color(zone.color, 1.0))
		for point: Vector2 in _face:
			_blend(image, point, Color(0.9, 0.1, 0.15, 0.15))
		var ground: float = to_local(rig.to_global(rig.standing_point())).y
		_line(image, Vector2(-260, ground), Vector2(250, ground), Color("53604f"))
	for points: PackedVector2Array in [result.outside, result.face_overlap, result.below_ground]:
		for point: Vector2 in points:
			_blend(image, point, Color.RED)
	return image

# --- Private ---

func _to_pixels(sprite: Sprite2D, image: Image) -> Transform2D:
	var transform: Transform2D = sprite.global_transform.affine_inverse() * global_transform
	transform.origin += Vector2(image.get_size()) * 0.5 - sprite.offset
	return transform


func _opaque(image: Image, pixel: Vector2) -> bool:
	return Rect2(Vector2.ZERO, Vector2(image.get_size())).has_point(pixel) \
		and image.get_pixelv(Vector2i(pixel.floor())).a >= ALPHA_THRESHOLD


func _opaque_points(sprite: Sprite2D) -> PackedVector2Array:
	var image: Image = sprite.texture.get_image()
	var to_fixture: Transform2D = global_transform.affine_inverse() * sprite.global_transform
	var offset: Vector2 = sprite.offset - Vector2(image.get_size()) * 0.5
	var points: PackedVector2Array = PackedVector2Array()
	for y: int in image.get_height():
		for x: int in image.get_width():
			if image.get_pixel(x, y).a >= ALPHA_THRESHOLD:
				points.append(to_fixture * (Vector2(x + 0.5, y + 0.5) + offset))
	return points


func _zone_polygon(zone: Polygon2D) -> PackedVector2Array:
	return (global_transform.affine_inverse() * zone.global_transform) * zone.polygon


func _zone_samples(zone: Polygon2D) -> PackedVector2Array:
	var polygon: PackedVector2Array = _zone_polygon(zone)
	var bounds: Rect2 = Rect2(polygon[0], Vector2.ZERO)
	for point: Vector2 in polygon:
		bounds = bounds.expand(point)
	var samples: PackedVector2Array = PackedVector2Array()
	for y: int in range(floori(bounds.position.y), ceili(bounds.end.y)):
		for x: int in range(floori(bounds.position.x), ceili(bounds.end.x)):
			var point: Vector2 = Vector2(x + 0.5, y + 0.5)
			if Geometry2D.is_point_in_polygon(point, polygon):
				samples.append(point)
	return samples


func _paint_children(image: Image, parent: Node) -> void:
	for child: Node in parent.get_children():
		if child is Sprite2D:
			var sprite: Sprite2D = child as Sprite2D
			if sprite.is_visible_in_tree() and sprite.texture != null:
				_paint_texture(image, sprite.texture.get_image(), sprite, sprite.offset)
		elif child is AnimatedSprite2D:
			var animated: AnimatedSprite2D = child as AnimatedSprite2D
			_paint_texture(image, animated.sprite_frames.get_frame_texture(animated.animation, 0).get_image(), animated, animated.offset)
		_paint_children(image, child)


func _paint_texture(canvas: Image, texture: Image, sprite: Node2D, offset: Vector2) -> void:
	var to_fixture: Transform2D = global_transform.affine_inverse() * sprite.global_transform
	var source_rect: Rect2 = Rect2(offset - Vector2(texture.get_size()) * 0.5, Vector2(texture.get_size()))
	var bounds: Rect2 = to_fixture * source_rect
	var inverse: Transform2D = to_fixture.affine_inverse()
	for y: int in range(floori(bounds.position.y), ceili(bounds.end.y)):
		for x: int in range(floori(bounds.position.x), ceili(bounds.end.x)):
			var point: Vector2 = Vector2(x + 0.5, y + 0.5)
			var pixel: Vector2 = inverse * point - source_rect.position
			if Rect2(Vector2.ZERO, Vector2(texture.get_size())).has_point(pixel):
				var color: Color = texture.get_pixelv(Vector2i(pixel.floor()))
				if color.a > 0.0:
					_blend(canvas, point, color)


func _blend(image: Image, point: Vector2, color: Color) -> void:
	var pixel: Vector2i = Vector2i((point + REPORT_ORIGIN).floor())
	if Rect2i(Vector2i.ZERO, image.get_size()).has_point(pixel):
		image.set_pixelv(pixel, image.get_pixelv(pixel).blend(color))


func _line(image: Image, start: Vector2, end: Vector2, color: Color) -> void:
	var steps: int = ceili(maxf(absf(end.x - start.x), absf(end.y - start.y)))
	for index: int in steps + 1:
		_blend(image, start.lerp(end, float(index) / float(maxi(steps, 1))), color)
