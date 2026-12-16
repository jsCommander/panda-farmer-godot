class_name ExplorationFog extends ColorRect

# --- Constants ---

const MASK_STEP: float = 12.0
const STAMP_SPACING: float = 12.0
const REVEAL_RADIUS: float = 300.0
const EDGE_WIDTH: float = 65.0
const SHRINE_EDGE: float = 58.0

# --- State ---

var _surface: ShaderMaterial
var _mask: Image
var _texture: ImageTexture
var _last_stamp: Vector2 = Vector2.INF

# --- Lifecycle ---

func _ready() -> void:
	_surface = material.duplicate() as ShaderMaterial
	material = _surface
	# Red records footsteps; green records areas lit by shrines.
	_mask = Image.create_empty(ceili(size.x / MASK_STEP), ceili(size.y / MASK_STEP), false, Image.FORMAT_RGB8)
	_texture = ImageTexture.create_from_image(_mask)
	_surface.set_shader_parameter("explored", _texture)
	_surface.set_shader_parameter("map_size", size)
	_surface.set_shader_parameter("radius", REVEAL_RADIUS)


# --- Public ---

func reveal(world_point: Vector2) -> void:
	var center: Vector2 = get_global_transform().affine_inverse() * world_point
	_surface.set_shader_parameter("focus", center)
	if center.distance_squared_to(_last_stamp) < STAMP_SPACING * STAMP_SPACING:
		return
	_last_stamp = center
	_stamp(center)
	_texture.update(_mask)


func light_area(world_area: Rect2) -> void:
	var local_area: Rect2 = get_global_transform().affine_inverse() * world_area
	# Don't fade along the outside edge of the map.
	var falloff_area: Rect2 = local_area
	if local_area.position.x <= 0.0:
		falloff_area = falloff_area.grow_side(SIDE_LEFT, SHRINE_EDGE)
	if local_area.position.y <= 0.0:
		falloff_area = falloff_area.grow_side(SIDE_TOP, SHRINE_EDGE)
	if local_area.end.x >= size.x:
		falloff_area = falloff_area.grow_side(SIDE_RIGHT, SHRINE_EDGE)
	if local_area.end.y >= size.y:
		falloff_area = falloff_area.grow_side(SIDE_BOTTOM, SHRINE_EDGE)
	var scale_to_mask: Vector2 = Vector2(_mask.get_size()) / size
	var extent: Rect2 = local_area.grow(SHRINE_EDGE)
	var top_left: Vector2i = Vector2i((extent.position * scale_to_mask).floor()).max(Vector2i.ZERO)
	var bottom_right: Vector2i = Vector2i((extent.end * scale_to_mask).ceil()).min(_mask.get_size())
	for y: int in range(top_left.y, bottom_right.y):
		for x: int in range(top_left.x, bottom_right.x):
			var point: Vector2 = (Vector2(x, y) + Vector2(0.5, 0.5)) / scale_to_mask
			var inward: Vector2 = (point - falloff_area.position).min(falloff_area.end - point)
			var coverage: float = smoothstep(-SHRINE_EDGE, SHRINE_EDGE, minf(inward.x, inward.y))
			var pixel: Color = _mask.get_pixel(x, y)
			pixel.g = minf(1.0, pixel.g + coverage)
			_mask.set_pixel(x, y, pixel)
	_texture.update(_mask)


# --- Private ---

func _stamp(center: Vector2) -> void:
	var scale_to_mask: Vector2 = Vector2(_mask.get_size()) / size
	var top_left: Vector2i = Vector2i(((center - Vector2.ONE * REVEAL_RADIUS) * scale_to_mask).floor()).max(Vector2i.ZERO)
	var bottom_right: Vector2i = Vector2i(((center + Vector2.ONE * REVEAL_RADIUS) * scale_to_mask).ceil()).min(_mask.get_size())
	for y: int in range(top_left.y, bottom_right.y):
		for x: int in range(top_left.x, bottom_right.x):
			var point: Vector2 = (Vector2(x, y) + Vector2(0.5, 0.5)) / scale_to_mask
			var visible_amount: float = 1.0 - smoothstep(REVEAL_RADIUS - EDGE_WIDTH, REVEAL_RADIUS, point.distance_to(center))
			var pixel: Color = _mask.get_pixel(x, y)
			if visible_amount > pixel.r:
				pixel.r = visible_amount
				_mask.set_pixel(x, y, pixel)
