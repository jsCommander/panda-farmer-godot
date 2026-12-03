class_name PetGrowthFixture extends Node2D

class Measurement extends RefCounted:
	# --- State ---

	var bounds: Rect2
	var area: float = 0.0
	var issues: PackedStringArray = []

# --- Constants ---

const ALPHA_THRESHOLD: float = 0.5
const MIN_WIDTH_GROWTH: float = 1.1
const MIN_AREA_GROWTH: float = 1.5
const GEOMETRY_TOLERANCE: float = 0.75
const REPORT_SIZE: Vector2i = Vector2i(900, 280)

# --- @onready ---

@onready var fighters: Array[BattleFighter] = [%Form1, %Form2, %Form3]

# --- State ---

var rigs: Array[IllustratedRig] = []

# --- Public ---

func configure(pet: PetData) -> void:
	var forms: Array[EnemyData] = [pet.actor]
	forms.append_array(pet.upgrades)
	rigs.clear()
	for index: int in forms.size():
		fighters[index].configure(forms[index], Constants.BATTLE_PET_SLOT, index)
		rigs.append(fighters[index].visual.get_child(0) as IllustratedRig)


func measure() -> Array[Measurement]:
	var measurements: Array[Measurement] = []
	for index: int in rigs.size():
		var result: Measurement = _measure_sprite(rigs[index].artwork, fighters[index].position)
		var height: float = Constants.PET_FORM_HEIGHTS[index]
		if absf(result.bounds.size.y - height) > GEOMETRY_TOLERANCE:
			result.issues.append("visible height %.2f; requires %.0f" % [result.bounds.size.y, height])
		if absf(result.bounds.end.y) > GEOMETRY_TOLERANCE:
			result.issues.append("visible bottom %.2f; requires ground at 0" % result.bounds.end.y)
		if absf(result.bounds.get_center().x) > GEOMETRY_TOLERANCE:
			result.issues.append("visible horizontal centre %.2f; requires 0" % result.bounds.get_center().x)
		if not _frame(index).grow(GEOMETRY_TOLERANCE).encloses(result.bounds):
			result.issues.append("visible bounds %s leave the shared form frame %s" % [result.bounds, _frame(index)])
		if index > 0:
			var previous: Measurement = measurements[index - 1]
			if result.bounds.size.y <= previous.bounds.size.y:
				result.issues.append("height did not grow: %.2f -> %.2f" % [previous.bounds.size.y, result.bounds.size.y])
			if result.bounds.size.x < previous.bounds.size.x * MIN_WIDTH_GROWTH:
				result.issues.append("width did not grow by %.0f%%: %.2f -> %.2f" % [(MIN_WIDTH_GROWTH - 1.0) * 100.0, previous.bounds.size.x, result.bounds.size.x])
			if result.area < previous.area * MIN_AREA_GROWTH:
				result.issues.append("opaque area %.2f -> %.2f; requires at least +%.0f%%" % [previous.area, result.area, (MIN_AREA_GROWTH - 1.0) * 100.0])
		measurements.append(result)
	return measurements


func report(measurements: Array[Measurement]) -> Image:
	var image: Image = Image.create(REPORT_SIZE.x, REPORT_SIZE.y, false, Image.FORMAT_RGBA8)
	image.fill(Color("f2f2ed"))
	for index: int in rigs.size():
		var sprite: Sprite2D = rigs[index].artwork
		var texture: Image = sprite.texture.get_image()
		var transform: Transform2D = global_transform.affine_inverse() * sprite.global_transform
		var bounds: Rect2 = transform * sprite.get_rect()
		var inverse: Transform2D = transform.affine_inverse()
		for y: int in range(floori(bounds.position.y), ceili(bounds.end.y)):
			for x: int in range(floori(bounds.position.x), ceili(bounds.end.x)):
				var pixel: Vector2 = inverse * Vector2(x + 0.5, y + 0.5)
				if sprite.get_rect().has_point(pixel):
					_blend(image, Vector2(x, y), texture.get_pixelv(Vector2i(pixel.floor())))
		var origin: Vector2 = fighters[index].position
		_outline(image, Rect2(_frame(index).position + origin, _frame(index).size), Color("3e945e"))
		var measured: Rect2 = measurements[index].bounds
		_outline(image, Rect2(measured.position + origin, measured.size),
			Color("307ac5") if measurements[index].issues.is_empty() else Color("c52e30"))
		_line(image, origin + Vector2(-125, 0), origin + Vector2(125, 0), Color("53604f"))
	return image

# --- Private ---

func _measure_sprite(sprite: Sprite2D, standing: Vector2) -> Measurement:
	var result: Measurement = Measurement.new()
	var image: Image = sprite.texture.get_image()
	var minimum: Vector2 = Vector2(image.get_size())
	var maximum: Vector2 = Vector2.ZERO
	var count: int = 0
	for y: int in image.get_height():
		for x: int in image.get_width():
			if image.get_pixel(x, y).a >= ALPHA_THRESHOLD:
				minimum = minimum.min(Vector2(x, y))
				maximum = maximum.max(Vector2(x + 1, y + 1))
				count += 1
	var transform: Transform2D = global_transform.affine_inverse() * sprite.global_transform
	result.bounds = transform * Rect2(minimum + sprite.get_rect().position, maximum - minimum)
	result.bounds.position -= standing
	result.area = float(count) * absf(transform.determinant())
	return result


func _frame(index: int) -> Rect2:
	var height: float = Constants.PET_FORM_HEIGHTS[index]
	var width: float = height * 540.0 / 420.0
	return Rect2(Vector2(-width * 0.5, -height), Vector2(width, height))


func _blend(image: Image, point: Vector2, color: Color) -> void:
	var pixel: Vector2i = Vector2i(point.floor())
	if Rect2i(Vector2i.ZERO, image.get_size()).has_point(pixel):
		image.set_pixelv(pixel, image.get_pixelv(pixel).blend(color))


func _outline(image: Image, bounds: Rect2, color: Color) -> void:
	var corners: PackedVector2Array = PackedVector2Array([bounds.position,
		Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)])
	for index: int in corners.size():
		_line(image, corners[index], corners[(index + 1) % corners.size()], color)


func _line(image: Image, start: Vector2, end: Vector2, color: Color) -> void:
	var steps: int = ceili(maxf(absf(end.x - start.x), absf(end.y - start.y)))
	for index: int in steps + 1:
		_blend(image, start.lerp(end, float(index) / float(maxi(steps, 1))), color)
