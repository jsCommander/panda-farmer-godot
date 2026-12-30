class_name RecipeShelf extends SubViewportContainer

# --- Constants ---

const SCROLL: Texture2D = preload("res://assets/images/places/recipe.png")

# --- Signals ---

signal selected(index: int)
signal inspecting(title: String)
signal dismissed

# --- @onready ---

@onready var camera: Camera3D = %Camera
@onready var bookcase: Sprite3D = %Bookcase
@onready var elephant: Sprite3D = %Elephant
@onready var hero: Sprite3D = %Hero
@onready var portrait: SubViewport = %Portrait

# --- State ---

var _scrolls: Array[Sprite3D] = []
var _titles: Array[String] = []
var _hovered: int = -1
var _clock: float = 0.0

# --- Lifecycle ---

func _ready() -> void:
	hero.texture = portrait.get_texture()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	elephant.position.y = -0.25 + 0.045 * sin(_clock * 2.8)
	var mouse: Vector2 = get_local_mouse_position()
	var index: int = _at(mouse)
	if _hovered != index:
		_hovered = index
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if index >= 0 else CURSOR_ARROW
		inspecting.emit(_titles[index] if index >= 0 else "")
	for i: int in _scrolls.size():
		_scrolls[i].modulate = Color(1.18, 1.12, 1.0) if i == index else Color.WHITE


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var index: int = _at(event.position)
		accept_event()
		if index >= 0:
			selected.emit(index)
		else:
			dismissed.emit()

# --- Public ---

func arrange(entries: Array[BuildCatalog.Entry]) -> void:
	for scroll: Sprite3D in _scrolls:
		scroll.hide()
		scroll.queue_free()
	_scrolls.clear()
	_titles.clear()
	_hovered = -1
	var columns: int = ceili(entries.size() / 2.0)
	for i: int in entries.size():
		var scroll: Sprite3D = Sprite3D.new()
		scroll.texture = SCROLL
		scroll.pixel_size = 0.00242
		var row: int = int(i >= columns)
		var count: int = columns if row == 0 else entries.size() - columns
		scroll.position = Vector3((i % columns - (count - 1) * 0.5) * 5.2 / count, 0.45 if row == 0 else -1.6, 0.1)
		scroll.rotation.z = 0.055 * sin(i * 7.8)
		scroll.render_priority = 1
		bookcase.add_child(scroll)
		var emblem: Sprite3D = Sprite3D.new()
		emblem.texture = entries[i].artwork
		emblem.modulate = entries[i].tint
		emblem.pixel_size = 0.7 / maxf(emblem.texture.get_width(), emblem.texture.get_height())
		emblem.position = Vector3(0, 0.05, 0.02)
		emblem.render_priority = 2
		scroll.add_child(emblem)
		_scrolls.append(scroll)
		_titles.append(entries[i].title)


func scroll_center(index: int) -> Vector2:
	return camera.unproject_position(_scrolls[index].global_position)

# --- Private ---

func _at(mouse: Vector2) -> int:
	for i: int in _scrolls.size():
		var delta: Vector2 = (mouse - scroll_center(i)).abs() / size.y
		if delta.x < 0.074 and delta.y < 0.112:
			return i
	return -1
