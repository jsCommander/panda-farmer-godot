class_name ExplorationShrine extends Node2D

# --- Constants ---

const REACH: float = 132.0

# --- Signals ---

signal activated(area: Rect2)

# --- Exports ---

@export var reveal_area: Rect2

# --- @onready ---

@onready var sprite: Sprite2D = %ShrineArt

# --- State ---

var _active: bool = false

# --- Lifecycle ---

func _draw() -> void:
	if _active:
		draw_circle(Vector2.ZERO, 51.0, Color(0.96, 0.86, 0.44, 0.21), true, -1.0, true)
		draw_arc(Vector2.ZERO, 51.0, 0.0, TAU, 48, Color(1.0, 0.94, 0.64, 0.8), 3.0, true)


# --- Public ---

func can_activate(from: Vector2) -> bool:
	return not _active and global_position.distance_squared_to(from) <= REACH * REACH


func activate(from: Vector2) -> void:
	if not can_activate(from):
		return
	assert(reveal_area.has_area(), "An exploration shrine needs an authored area to reveal.")
	_active = true
	sprite.self_modulate = Color(1.12, 1.09, 1.0)
	queue_redraw()
	activated.emit(reveal_area)
