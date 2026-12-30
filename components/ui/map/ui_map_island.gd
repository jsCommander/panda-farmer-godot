@tool
class_name MapIsland extends Control

# --- Constants ---

const MARKER: PackedScene = preload("res://components/ui/map/ui_level_marker.tscn")
const REVEAL_PARTICLES: PackedScene = preload("res://components/effects/particles/scatter_particles.tscn")

# --- Signals ---

signal layout_changed
signal level_selected(id: String)

# --- Exports ---

@export var zone: ZoneData
## An island whose authored points receive levels from a generated campaign zone.
@export var generated_zone_id: String
@export var points: Array[MapPointData] = []:
	set(value):
		for point: MapPointData in points:
			if point != null and point.changed.is_connected(_on_points_changed):
				point.changed.disconnect(_on_points_changed)
		points = value
		for point: MapPointData in points:
			if point != null and not point.changed.is_connected(_on_points_changed):
				point.changed.connect(_on_points_changed)
		_on_points_changed()

# --- @onready ---

@onready var PD: GamePlayerState = null if Engine.is_editor_hint() else Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var AM: GameAudioManager = null if Engine.is_editor_hint() else Services.require(Constants.SERVICE_AUDIO) as GameAudioManager
@onready var zone_name: Backplate = %ZoneName
@onready var zone_label: Label = %Name
@onready var island_visual: TextureRect = %IslandVisual
@onready var reveal_material: ShaderMaterial = island_visual.material as ShaderMaterial

# --- State ---

var _markers: Array[LevelMarker] = []
var _landmark: Sprite2D
var _presenting_reveal: bool = false
var _shake_strength: float = 0.0
var _shake_time: float = 0.0

# --- Lifecycle ---

func _ready() -> void:
	set_process(false)
	island_visual.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if not Engine.is_editor_hint():
		var id: String = generated_zone_id if zone == null else zone.id
		_landmark = Sprite2D.new()
		_landmark.texture = load("res://assets/images/places/prop_%s.png" % id)
		_landmark.position = size * Vector2(0.5, 0.41)
		var art: Vector2 = _landmark.texture.get_size()
		_landmark.scale = Vector2.ONE * minf(size.x, size.y) * 0.63 / maxf(art.x, art.y)
		island_visual.add_child(_landmark)
	set_notify_transform(true)
	_on_points_changed()


func _process(delta: float) -> void:
	_shake_time += delta
	island_visual.position = Vector2(sin(_shake_time * 67.0), cos(_shake_time * 83.0)) * _shake_strength
	island_visual.rotation = sin(_shake_time * 53.0) * _shake_strength * 0.0008


func _exit_tree() -> void:
	if _presenting_reveal:
		_stop_reveal_sfx()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		layout_changed.emit()


# --- Handlers ---

func _on_points_changed() -> void:
	if not is_instance_valid(zone_label):
		return
	for marker: LevelMarker in _markers:
		marker.free()
	_markers.clear()
	for point: MapPointData in points:
		if point == null or point.level == null:
			continue
		var marker: LevelMarker = MARKER.instantiate()
		marker.level = point.level
		marker.position = point.position - marker.size * 0.5
		marker.level_selected.connect(level_selected.emit)
		add_child(marker)
		_markers.append(marker)
	if not Engine.is_editor_hint():
		refresh()
	layout_changed.emit()

# --- Public ---

func bind_zone(value: ZoneData) -> void:
	assert(value == null or value.levels.size() == points.size(),
		"Map island %s needs one map point per generated level." % name)
	zone = value
	var layout: Array[MapPointData] = []
	for index: int in points.size():
		var point: MapPointData = points[index].duplicate()
		point.level = value.levels[index] if value != null else null
		layout.append(point)
	points = layout


func points_in(canvas: CanvasItem) -> Array[MapPointData]:
	var result: Array[MapPointData] = []
	var transform_to_map: Transform2D = canvas.get_global_transform().affine_inverse() * get_global_transform()
	for point: MapPointData in points:
		if point == null or point.level == null:
			continue
		var map_point: MapPointData = MapPointData.new()
		map_point.position = transform_to_map * point.position
		map_point.level = point.level
		for bend: Vector2 in point.route_to_next:
			map_point.route_to_next.append(transform_to_map * bend)
		result.append(map_point)
	return result


func level_at(point: Vector2) -> CampaignLevelData:
	for marker: LevelMarker in _markers:
		if marker.contains_world_point(point):
			return marker.level
	return null


func set_selected(level: CampaignLevelData) -> void:
	for marker: LevelMarker in _markers:
		marker.set_selected(marker.level == level)


func refresh() -> void:
	if _presenting_reveal:
		return
	var unlocked: bool = PD.campaign.is_zone_available(zone) \
		and not PD.campaign.pending_zone_reveal_ids.has(zone.id)
	_set_reveal_progress(1.0 if unlocked else 0.0)
	for marker: LevelMarker in _markers:
		marker.hide()
		marker.refresh()
	zone_name.hide()


func chart_title() -> String:
	var center: Vector2 = get_global_rect().get_center() / 100.0
	return "%s  ·  %d:%d" % [zone.display_name, roundi(center.x), roundi(center.y)]


func reveal() -> void:
	assert(reveal_material != null, "Map island %s needs a reveal material for its unlock animation." % name)
	_presenting_reveal = true
	_shake_time = 0.0
	island_visual.pivot_offset = size * 0.5
	island_visual.z_index = 2
	reveal_material.set_shader_parameter("reveal_color", zone.color.lightened(0.65))
	_set_reveal_progress(0.0)
	zone_name.hide()
	set_process(true)
	AM.play_sfx(Constants.Sfx.MAGIC)
	var anticipation: Tween = create_tween().set_parallel(true)
	anticipation.tween_property(island_visual, "scale", Vector2.ONE * 0.92, 0.22).set_trans(Tween.TRANS_QUAD)
	anticipation.tween_property(self, "_shake_strength", 5.04, 0.22)
	await anticipation.finished
	var rise: Tween = create_tween().set_parallel(true)
	rise.tween_property(island_visual, "scale", Vector2.ONE * 1.16, 0.95).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	rise.tween_property(self, "_shake_strength", 14.0, 0.95)
	await rise.finished
	AM.stop_sfx(Constants.Sfx.MAGIC)
	AM.play_sfx(Constants.Sfx.COMPLETE)
	_show_reveal_particles()
	var appearance: Tween = create_tween().set_parallel(true)
	appearance.tween_method(_set_reveal_progress, 0.0, 1.0, 0.65).set_trans(Tween.TRANS_SINE)
	appearance.tween_property(self, "_shake_strength", 0.0, 0.3)
	appearance.tween_property(island_visual, "scale", Vector2.ONE, 1.1).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	await appearance.finished
	set_process(false)
	island_visual.position = Vector2.ZERO
	island_visual.rotation = 0.0
	island_visual.scale = Vector2.ONE
	island_visual.z_index = 0
	_stop_reveal_sfx()
	_presenting_reveal = false

# --- Private ---

func _set_reveal_progress(value: float) -> void:
	reveal_material.set_shader_parameter("reveal_progress", value)
	_landmark.modulate = Color(0.47, 0.65, 0.7, 0.65).lerp(Color.WHITE, value)


func _show_reveal_particles() -> void:
	var pool: EffectPool = get_tree().get_first_node_in_group("effect_pool") as EffectPool
	if pool == null:
		return
	var particles: ParticleEffectData = ParticleEffectData.new()
	particles.texture = zone.particle_texture
	particles.emission_space = island_visual.get_global_transform()
	particles.target = particles.emission_space * Vector2(size.x * 0.5, 0.0)
	pool.show(particles.emission_space * (size * 0.5), REVEAL_PARTICLES, particles)


func _stop_reveal_sfx() -> void:
	AM.stop_sfx(Constants.Sfx.MAGIC)
	AM.stop_sfx(Constants.Sfx.COMPLETE)
