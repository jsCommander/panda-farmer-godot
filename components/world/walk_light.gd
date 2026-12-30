extends RefCounted

# --- Enums ---

enum Source { LAMP, CAMPFIRE, FORGE }

# --- Constants ---

const DAY_SECONDS: float = 720.0
const SURFACE: Shader = preload("res://resources/walk_surface.gdshader")
const SPRITE: Shader = preload("res://resources/walk_sprite.gdshader")
const SHADOW: Shader = preload("res://resources/walk_shadow.gdshader")
const GLOW: Shader = preload("res://resources/walk_glow.gdshader")
const STORE: Texture2D = preload("res://assets/images/places/storehouse.png")
const LANTERN: Texture2D = preload("res://assets/images/icons/skills/cards/forge/warm_light.png")
const FIRE: Texture2D = preload("res://assets/images/camp/fire.png")
const HEARTH: Texture2D = preload("res://assets/images/workshop/hearth.png")
const SMITH: Texture2D = preload("res://assets/images/places/smithhouse.png")

# --- State ---

var indoors: bool = false
var _sources: PackedVector4Array = PackedVector4Array()
var _campfire: int = -1
var _materials: Array[ShaderMaterial] = []
var _paint: Dictionary[Vector2i, Dictionary] = {}
var _shadows: Dictionary[bool, ShaderMaterial] = {}
var _last_tick: int = -1

# --- Public ---

func source(kind: Source, point: Vector2, radius: float, power: float) -> void:
	assert(_sources.size() < 6, "Increase the lights array in walk_light.gdshaderinc")
	if kind == Source.CAMPFIRE:
		_campfire = _sources.size()
	_sources.append(Vector4(point.x, point.y, -radius if kind == Source.LAMP else radius, power))
	for material: ShaderMaterial in _materials:
		_bind_sources(material)


func update(seconds: float = Time.get_ticks_msec() * 0.001) -> float:
	var tick: int = floori(seconds * 30)
	var phase: float = seconds * TAU / DAY_SECONDS + 0.41
	var altitude: float = sin(phase)
	var day: float = 0.0 if indoors else smoothstep(-0.15, 0.38, altitude)
	var sun: Vector2 = Vector2(cos(phase), -0.22) * day
	var warm: float = 1.0 - smoothstep(0.12, 0.78, altitude)
	var sky: Vector3 = Vector3(0.34, 0.42, 0.72).lerp(Vector3.ONE, day)
	sky += Vector3(0.17, -0.12 - 0.15 * smoothstep(-0.2, 0.3, -cos(phase)), -0.38) * warm * day
	if indoors:
		sky = Vector3(0.54, 0.49, 0.59)
	var t: float = seconds + (2.1 if indoors else 0.0)
	var flicker: float = 1.0 + 0.086 * sin(t * 7.1) + 0.055 * sin(t * 13.3) + 0.032 * sin(t * 19.7)
	var forge: float = 1.0 + 0.105 * sin(t * 5.2) + 0.062 * sin(t * 11.6) + 0.034 * sin(t * 16.9)
	if tick != _last_tick:
		_last_tick = tick
		for material: ShaderMaterial in _materials:
			if material.shader == SHADOW:
				material.set_shader_parameter("sun", sun)
			else:
				if material.shader != GLOW:
					material.set_shader_parameter("sky", sky)
				material.set_shader_parameter("flicker", Vector2(flicker, forge))
			material.set_shader_parameter("daylight", day)
	return flicker


func surface(art: Texture2D, tint: Color = Color.WHITE, tiling: Vector2 = Vector2.ONE) -> ShaderMaterial:
	var material: ShaderMaterial = _make(SURFACE)
	material.set_shader_parameter("art", art)
	material.set_shader_parameter("tint", tint)
	material.set_shader_parameter("tiling", tiling)
	return material


func paint(sprite: Sprite3D) -> void:
	var art: Texture2D = sprite.texture
	if art == LANTERN or art == FIRE or art == HEARTH or art == SMITH or art == STORE:
		_glow(sprite)
	var standing: bool = sprite.billboard == BaseMaterial3D.BILLBOARD_ENABLED
	var layer: Vector2i = Vector2i(int(standing), sprite.render_priority)
	if not _paint.has(layer):
		var textures: Dictionary[Texture2D, ShaderMaterial] = {}
		_paint[layer] = textures
	if _paint[layer].has(art):
		sprite.material_override = _paint[layer][art]
		return
	var material: ShaderMaterial = _make(SPRITE)
	material.render_priority = sprite.render_priority
	material.set_shader_parameter("art", art)
	material.set_shader_parameter("standing", standing)
	material.set_shader_parameter("burning", art == FIRE or art == HEARTH or art == SMITH)
	material.set_shader_parameter("lantern", art == LANTERN)
	material.set_shader_parameter("house", art == STORE or art == SMITH)
	material.set_shader_parameter("store", art == STORE)
	material.set_shader_parameter("bonfire", art == FIRE)
	material.set_shader_parameter("hearth", art == HEARTH)
	sprite.material_override = material
	_paint[layer][art] = material


func shadow(cap: bool) -> ShaderMaterial:
	if not _shadows.has(cap):
		var material: ShaderMaterial = _make(SHADOW)
		material.render_priority = -1
		material.set_shader_parameter("rounded_cap", cap)
		_shadows[cap] = material
	return _shadows[cap]

# --- Private ---

func _make(shader: Shader) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	_materials.append(material)
	_bind_sources(material)
	_last_tick = -1
	return material


func _bind_sources(material: ShaderMaterial) -> void:
	if material.shader == GLOW:
		return
	var slots: PackedVector4Array = _sources.duplicate()
	slots.resize(6)
	material.set_shader_parameter("lights", slots)
	material.set_shader_parameter("count", _sources.size())
	material.set_shader_parameter("campfire", _campfire)


func _glow(sprite: Sprite3D) -> void:
	var art: Texture2D = sprite.texture
	var lamp: bool = art == LANTERN
	var material: ShaderMaterial = _make(GLOW)
	material.render_priority = 3
	material.set_shader_parameter("lamp", lamp)
	material.set_shader_parameter("fire", not lamp and art != STORE)
	material.set_shader_parameter("sparks", art == FIRE)
	var center: Vector2 = Vector2(0.5, 0.61)
	var width: float = 5.2
	if lamp:
		width = 10.0
	elif art == STORE:
		center = Vector2(0.65, 0.68)
		width = 2.6
	elif art == SMITH:
		center.y = 0.85
		width = 3.3
	elif art == HEARTH:
		center.y = 0.77
		width = 6.2
	var halo: MeshInstance3D = MeshInstance3D.new()
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE * width
	var offset: Vector2 = (sprite.offset + (center - Vector2.ONE * 0.5) * art.get_size() * Vector2(1,-1)) * sprite.pixel_size
	quad.center_offset = Vector3(offset.x, offset.y, 0.02)
	quad.material = material
	halo.mesh = quad
	sprite.add_child(halo)
